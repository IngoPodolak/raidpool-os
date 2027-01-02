"""Videobild für das Programm YouTube über das installierte Chrome: eigenes Profil, ein schlichtes App-Fenster, darin nur der offizielle Player.
Wird von bildfenster.py gerufen und spricht dieselbe Sprache (JSON-Zeilen). Chrome läuft unverändert und ohne Fernsteuerung, die Seite meldet sich
über eine Verbindung auf diesem Laptop. Kommt sie nicht zustande, übernimmt das Fenster mit WebKit."""
import asyncio
import json
import os
import re
import secrets
import shutil
import signal
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

from aiohttp import WSMsgType, web

WEB = Path(__file__).resolve().parent.parent / "web"
DATEN = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os/youtube"
ANMELDEN = "https://accounts.google.com/ServiceLogin?service=youtube&hl=de&continue=https%3A%2F%2Fwww.youtube.com%2F"
VERLAUF = "https://www.youtube.com/feed/history"
GEDULD = float(os.environ.get("RPOS_BILD_GEDULD", 15))   # so lange darf Chrome bis zur ersten Meldung brauchen


def finde():
    """(Aufruf, Ordner des Profils) oder None. Chrome aus dem Flatpak darf nur in seinen eigenen Ordner schreiben."""
    if os.environ.get("RPOS_BILD") == "webkit":
        return None
    for n in ("google-chrome-stable", "google-chrome", "microsoft-edge-stable", "brave-browser", "chromium"):
        p = shutil.which(n)
        if p and not os.path.realpath(p).startswith("/snap") and os.path.realpath(p) != "/usr/bin/snap":
            return [p], DATEN / "chrome"
    for n in ("com.google.Chrome", "org.chromium.Chromium", "com.microsoft.Edge", "com.brave.Browser"):
        if any((d / n).exists() for d in (Path("/var/lib/flatpak/app"), Path.home() / ".local/share/flatpak/app")):
            return ["flatpak", "run", "--die-with-parent", n], Path.home() / ".var/app" / n / "data/raidpool-youtube"
    return None


def raus(d):
    sys.stdout.write((d if isinstance(d, str) else json.dumps(d)) + "\n")
    sys.stdout.flush()


class Bild:
    def __init__(self, eltern, chrome, ordner):
        self.eltern, self.chrome, self.ordner = eltern, chrome, ordner
        self.geheim = secrets.token_urlsafe(24)
        self.ws, self.vor, self.alles, self.p, self.ersatz, self.an = None, [], [], None, None, None

    # ---------- Seite und Verbindung: nur für dieses eine Chrome
    async def seite(self, q):
        if q.query.get("k") != self.geheim:
            raise web.HTTPForbidden
        t = (WEB / "yt.html").read_text().replace("<title>YouTube", f"<title>bild:{self.eltern}").replace('src="/yt.js"', f'src="/yt.js?k={self.geheim}"')
        return web.Response(text=t, content_type="text/html", headers={"Cache-Control": "no-store"})

    async def skript(self, q):
        if q.query.get("k") != self.geheim:
            raise web.HTTPForbidden
        t = (WEB / "yt.js").read_text()
        if h := os.environ.get("RPOS_TUBE"):   # nachgestelltes YouTube für die Prüfung
            t = t.replace('"https://www.youtube.com"', json.dumps(h))
        return web.Response(text=t, content_type="text/javascript", headers={"Cache-Control": "no-store"})

    async def draht(self, q):
        if q.query.get("k") != self.geheim or q.headers.get("Origin") != f"http://localhost:{self.port}":
            raise web.HTTPForbidden
        ws = web.WebSocketResponse(heartbeat=20)
        await ws.prepare(q)
        self.ws = ws
        async for m in ws:
            if m.type != WSMsgType.TEXT:
                continue
            try:
                d = json.loads(m.data)
            except ValueError:
                continue
            if "rand" in d:
                await asyncio.to_thread(self.schale, d)
                continue
            if d.get("da"):
                vor, self.vor = self.vor, []
                for z in vor:
                    await ws.send_str(z)
                self.stand(True)
            raus(d)
        if self.ws is ws:
            self.ws = None
        return ws

    def schale(self, d):
        """Chrome malt um sein Fenster noch einen Kopf. Der Schreibtisch muss wissen, wie groß er ist, und schneidet ihn weg."""
        t = json.dumps({"bild": {"pid": int(self.eltern), "rand": d["rand"], "weit": d.get("weit", 0), "ecke": d.get("ecke", 0)}})
        subprocess.run(["gdbus", "call", "--session", "--dest", "org.raidpool.Shell", "--object-path", "/org/raidpool/Shell", "--method", "org.raidpool.Shell.Do", json.dumps(t)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5, check=False)

    # ---------- Chrome
    def ruf(self, *a):
        extra = ["--no-sandbox", "--test-type"] if os.environ.get("RPOS_TUBE") else []
        return subprocess.Popen([*self.chrome, f"--user-data-dir={self.ordner}", "--no-first-run", "--no-default-browser-check", "--password-store=basic", "--ozone-platform=wayland",
                                 "--autoplay-policy=no-user-gesture-required", "--disable-background-timer-throttling", "--disable-backgrounding-occluded-windows",
                                 "--disable-renderer-backgrounding", "--hide-crash-restore-bubble", "--lang=de", *extra, *a],
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    def starte(self):
        self.ordner.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.ruhig()
        print("YouTube läuft über", self.chrome[-1], file=sys.stderr, flush=True)
        self.p = self.ruf(f"--app=http://localhost:{self.port}/bild-{self.eltern}?k={self.geheim}", "--window-size=960,600")

    def ruhig(self):
        """In diesem Profil weder Übersetzungen noch Passwörter anbieten, das läge mitten im Bild."""
        f = self.ordner / "Default/Preferences"
        try:
            d = json.loads(f.read_text())
        except (OSError, ValueError):
            d = {}
        d.setdefault("translate", {})["enabled"] = False
        d["credentials_enable_service"] = False
        try:
            f.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            f.write_text(json.dumps(d))
        except OSError as e:
            print("Profil:", e, file=sys.stderr, flush=True)

    def beende(self):
        if self.p and self.p.poll() is None:
            try:
                os.killpg(self.p.pid, signal.SIGTERM)   # nur dieses Chrome, das eigene des Benutzers läuft in einer anderen Gruppe
                self.p.wait(3)
            except (ProcessLookupError, subprocess.TimeoutExpired):
                pass

    # ---------- Konto: Gelesen werden nur die Namen der Cookies, nie ihr Inhalt
    def angemeldet(self):
        for f in (self.ordner / "Default/Network/Cookies", self.ordner / "Default/Cookies"):
            if f.exists():
                try:
                    with sqlite3.connect(f"file:{f}?mode=ro", uri=True, timeout=1) as c:
                        n = {x[0] for x in c.execute("select name from cookies where host_key like '%youtube.com'")}
                    return "LOGIN_INFO" in n and bool(n & {"SAPISID", "__Secure-3PAPISID"})
                except sqlite3.Error:
                    return self.an
        return False

    def stand(self, immer=False):
        an = bool(self.angemeldet())
        if immer or an != self.an:
            raus({"konto": an, **({"neu": 1} if an and self.an is False and not immer else {})})
        self.an = an

    async def schau(self):
        while True:   # Chrome schreibt neue Cookies mit etwas Verzug auf die Platte
            await asyncio.sleep(5)
            if not self.ersatz:
                self.stand()

    async def konto(self, was):
        if was == "stand":
            self.stand(True)
        elif was == "anmelden":
            self.ruf(f"--app={ANMELDEN}", "--window-size=560,760")
        elif was == "verlauf":
            self.ruf(f"--app={VERLAUF}", "--window-size=1200,800")
        elif was == "abmelden":
            await asyncio.to_thread(self.beende)
            for f in self.ordner.glob("Default/**/Cookies*"):
                f.unlink(missing_ok=True)
            self.stand(True)
            self.starte()

    # ---------- Aufträge des Programms
    async def auftrag(self, z):
        if self.ersatz:
            self.ersatz.stdin.write(z + "\n")
            self.ersatz.stdin.flush()
            return
        d = json.loads(z)
        if "konto" in d:
            return await self.konto(d["konto"])
        self.alles.append(z)
        del self.alles[:-60]
        if self.ws is not None and not self.ws.closed:   # ein leerer WebSocket von aiohttp gilt als „falsch“
            return await self.ws.send_str(z)
        self.vor.append(z)

    def webkit(self, grund):
        """Chrome kommt nicht. Ab jetzt übernimmt das bisherige Fenster und bekommt alles nachgereicht."""
        print("YouTube ohne Chrome:", grund, file=sys.stderr, flush=True)
        self.beende()
        self.ersatz = subprocess.Popen([sys.executable, str(Path(__file__).with_name("bildfenster.py")), self.eltern, "webkit"], stdin=subprocess.PIPE, text=True)
        for z in self.alles:
            self.ersatz.stdin.write(z + "\n")
        self.ersatz.stdin.flush()

    async def wache(self):
        t, da = time.monotonic(), False
        while not self.ersatz:
            await asyncio.sleep(.3)
            da = da or self.ws is not None
            if not da and time.monotonic() - t > GEDULD:
                return self.webkit("keine Meldung")
            if self.p.poll() is not None and self.ws is None:
                if not da:
                    return self.webkit(f"beendet mit {self.p.returncode}")
                da, t = False, time.monotonic()   # abgestürzt oder geschlossen: neu öffnen
                raus({"weg": 1})
                self.starte()

    async def lauf(self):
        app = web.Application()
        app.add_routes([web.get(f"/bild-{self.eltern}", self.seite), web.get("/yt.js", self.skript), web.get("/draht", self.draht)])
        r = web.AppRunner(app, access_log=None, shutdown_timeout=.2)
        await r.setup()
        s = web.TCPSite(r, "127.0.0.1", 0)
        await s.start()
        self.port = s._server.sockets[0].getsockname()[1]
        self.starte()
        ein = asyncio.StreamReader(limit=1 << 22)
        await asyncio.get_running_loop().connect_read_pipe(lambda: asyncio.StreamReaderProtocol(ein), sys.stdin)
        ende = asyncio.Event()
        for z in (signal.SIGTERM, signal.SIGINT):
            asyncio.get_running_loop().add_signal_handler(z, ende.set)

        async def lies():
            while z := await ein.readline():
                try:
                    await self.auftrag(z.decode().strip())
                except Exception as e:  # noqa: BLE001  (ein schlechter Auftrag darf die übrigen nicht aufhalten)
                    print("Auftrag:", e, file=sys.stderr, flush=True)
            ende.set()
        t = [asyncio.create_task(x) for x in (lies(), self.wache(), self.schau())]
        try:
            await ende.wait()
        finally:
            for x in t:
                x.cancel()
            if self.ersatz:
                self.ersatz.stdin.close()
            self.beende()


def lauf(eltern):
    """False: kein passendes Chrome da."""
    c = finde()
    if not c or not re.fullmatch(r"\d+", eltern):
        return False
    asyncio.run(Bild(eltern, *c).lauf())
    return True
