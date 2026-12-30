"""Netz während des Setups. Kabel hat Vorrang und wird jederzeit erkannt. Ohne Netz öffnet das Gerät ein eigenes WLAN,
über das man es bedienen und ins Heim-WLAN bringen kann. Danach schließt sich der Hotspot, denn die meisten WLAN-Karten
können nur eines von beidem."""
import asyncio
import ipaddress
import logging
import time

from . import system

AP, STA = "raidpool-hotspot", "raidpool-wlan"
SSID, KEY = "RAIDPool OS Setup", "raidpool-os"
HOME = "10.42.0.1"
FILES = "/etc/NetworkManager/system-connections/"


def parse(raw):
    """Zeilen aus „nmcli device“: Kabel verbunden, WLAN-Karte, womit sie verbunden ist."""
    lan, card, con = False, "", ""
    for f in map(system.nm, raw.splitlines()):
        if len(f) < 4:
            continue
        up = f[2].startswith("connected") and "externally" not in f[2]
        if f[1] == "ethernet" and up:
            lan = True
        if f[1] == "wifi" and not card and f[2] not in ("unmanaged", "unavailable"):
            card, con = f[0], f[3] if up else ""
    return lan, card, con


class Net:
    def __init__(self, run, mirrors, wait=10):
        self.run, self.mirrors, self.wait = run, mirrors, wait
        self.lan = self.online = self.busy = False
        self.card = self.con = self.error = self.joined = ""
        self.list, self.t0, self.tested, self.retry = [], time.monotonic(), 0, 0
        self.lock = asyncio.Lock()

    @property
    def ap(self):
        return self.con == AP

    def state(self, secret=False):
        return {"online": self.online, "lan": self.lan, "wifi": self.list, "busy": self.busy, "error": self.error, "joined": self.joined,
                "ap": {"n": SSID, "k": KEY if secret else ""} if self.ap else None}

    @staticmethod
    def guest(remote):
        """Kommt die Anfrage über den Hotspot?"""
        try:
            return ipaddress.ip_address(remote or "") in ipaddress.ip_network("10.42.0.0/24")
        except ValueError:
            return False

    async def test(self):
        for u in self.mirrors[:3]:
            try:
                await self.run("curl", "-sS", "-I", "-o", "/dev/null", "--connect-timeout", "5", "--max-time", "9", u)
                return True
            except system.Failed:
                pass
        return False

    async def look(self):
        old = (self.lan, self.con)
        self.lan, self.card, self.con = parse(await self.run("nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"))
        link = self.lan or (self.con and not self.ap)
        if not link:
            self.online = False
        elif old != (self.lan, self.con) or time.monotonic() - self.tested > (20 if self.online else 4):
            self.online, self.tested = await self.test(), time.monotonic()
        if self.lan and self.online:
            self.error = ""

    async def scan(self):
        found = [x for x in await system.wifi(self.run) if x["n"] != SSID]
        if found:
            self.list = found

    async def hotspot(self):
        self.retry = time.monotonic() + 60
        await self.scan()   # im eigenen WLAN lässt sich nicht mehr suchen
        await self.run("nmcli", "connection", "delete", AP, ok=(0, 10))
        await self.run("nmcli", "connection", "add", "type", "wifi", "con-name", AP, "ssid", SSID, "autoconnect", "no", "802-11-wireless.mode", "ap", "802-11-wireless.band", "bg",
                       "ipv4.method", "shared", "ipv4.addresses", HOME + "/24", "ipv6.method", "disabled",
                       "wifi-sec.key-mgmt", "wpa-psk", "wifi-sec.proto", "rsn", "wifi-sec.pairwise", "ccmp", "wifi-sec.psk", KEY)
        await self.run("nmcli", "--wait", "25", "connection", "up", AP, "ifname", self.card)
        logging.info("Hotspot offen: %s", SSID)

    async def watch(self):
        while True:
            try:
                async with self.lock:
                    await self.look()
                    if not (self.online or self.lan or self.con) and self.card and time.monotonic() - self.t0 > self.wait and time.monotonic() > self.retry:
                        await self.hotspot()
                        await self.look()
            except (system.Failed, OSError, ValueError) as e:
                logging.warning("Netz: %s", e)
            await asyncio.sleep(2.5)

    async def join(self, name, password):
        """Heim-WLAN verbinden. Klappt es nicht, kommt der Hotspot mit einer Erklärung zurück."""
        self.busy, self.error, self.joined = True, "", ""
        async with self.lock:
            was = self.ap
            try:
                if was:
                    await asyncio.sleep(1.5)   # die Antwort muss noch zum Handy
                    await self.run("nmcli", "connection", "down", AP, ok=(0, 10))
                    await asyncio.sleep(2)
                for turn in range(3):
                    try:
                        await self.run("nmcli", "device", "wifi", "rescan", "ssid", name, ok=(0, 1))
                        await asyncio.sleep(3)
                        await system.join(self.run, name, password)
                        break
                    except system.Failed as e:
                        if turn == 2 or any(t in str(e).lower() for t in ("secrets", "802.1x", "password")):
                            raise
                await self.look()
                self.joined = name
                if not self.online:
                    self.error = f"Mit „{name}“ verbunden, aber dort gibt es kein Internet"
            except system.Failed as e:
                logging.warning("WLAN: %s", e)
                self.error = (f"„{name}“ wurde nicht gefunden. Ist das WLAN in Reichweite?" if "could not be found" in str(e).lower() or "no network with ssid" in str(e).lower()
                              else f"„{name}“ hat die Verbindung abgelehnt. Bitte das Passwort prüfen")
                await self.run("nmcli", "connection", "delete", STA, ok=(0, 10))
                if was:
                    try:
                        await self.hotspot()
                    except system.Failed as x:
                        logging.warning("Hotspot: %s", x)
                await self.look()
            finally:
                self.busy = False


def saved():
    """Zugang zum Heim-WLAN für das fertige System."""
    try:
        with open(f"{FILES}{STA}.nmconnection") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return ""
    ssid = next((x[5:] for x in lines if x.startswith("ssid=")), "WLAN")
    return "\n".join(f"id={ssid}" if x.startswith("id=") else x for x in lines if not x.startswith("interface-name=")) + "\n"


class Demo(Net):
    """Nachgestelltes Netz für Klicktests."""

    def __init__(self, offline):
        super().__init__(None, [])
        self.online = self.lan = not offline
        self.list = [{"n": "Zuhause", "p": 88, "lock": True}, {"n": "Zuhause Gast", "p": 61, "lock": True}, {"n": "Nachbar 5G", "p": 34, "lock": True}] if offline else []
        self.con = AP if offline else ""

    async def watch(self):
        await asyncio.sleep(1e6)

    async def join(self, name, password):
        self.busy = True
        await asyncio.sleep(1.5)
        self.busy = False
        if password == "falsch-falsch":
            self.error = f"„{name}“ hat die Verbindung abgelehnt. Bitte das Passwort prüfen"
        else:
            self.online, self.joined, self.con = True, name, STA

