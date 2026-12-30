#!/usr/bin/env python3
"""Richtet nach der Installation von Proxmox den Rest ein: Home Assistant OS als VM, Benutzer, Apps. Zeigt den Fortschritt auf Port 80.

Jeder Schritt prüft zuerst, was schon da ist. Nach einem Abbruch oder Neustart geht es an derselben Stelle weiter."""
import asyncio
import html
import json
import logging
import os
import re
import shutil
import sys
from pathlib import Path

import aiohttp
from aiohttp import web

CFG = Path(os.environ.get("RPS_CFG", "/etc/raidpool-server/setup.json"))
STATE = Path(os.environ.get("RPS_STATE", "/etc/raidpool-server/state.json"))
RELEASE = "https://api.github.com/repos/home-assistant/operating-system/releases?per_page=30"
VM = "100"
log = logging.getLogger("raidpool-server")


async def sh(*cmd, ok=True):
    p = await asyncio.create_subprocess_exec(*map(str, cmd), stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
    out, err = await p.communicate()
    if p.returncode and ok:
        raise RuntimeError(f"{cmd[0]}: {err.decode(errors='replace').strip()[-300:]}")
    return out.decode(errors="replace")


def sizes(ram_mb, cores, free_gb):
    """Aufteilung: Proxmox behält 2 GB, Home Assistant mit allen Apps bekommt den Großteil."""
    return {"ram": max(4096, min(ram_mb - 2048, 32768) // 1024 * 1024), "cores": max(2, cores), "disk": int(max(64, min(free_gb * 0.7, 1000)))}


def pick(releases):
    """Neueste fertige Fassung für virtuelle Maschinen. Manche Versionen erscheinen nur für einzelne Geräte wie den Raspberry Pi."""
    for r in releases:
        for x in r["assets"]:
            if not r.get("prerelease") and not r.get("draft") and re.fullmatch(r"haos_ova-[\w.]+\.qcow2\.xz", x["name"]):
                return x["name"], x["browser_download_url"], (x.get("digest") or "").removeprefix("sha256:")
    raise RuntimeError("Kein passendes Abbild von Home Assistant OS gefunden")


class Job:
    def __init__(self, cfg):
        self.c, self.s = cfg, {"steps": [], "todo": [], "ha": "", "done": False, "error": ""}
        try:
            self.s.update(json.loads(STATE.read_text()), error="")
        except (OSError, ValueError):
            pass

    def save(self):
        STATE.write_text(json.dumps(self.s, ensure_ascii=False))

    def step(self, k, name, state="run", note=""):
        x = next((x for x in self.s["steps"] if x["k"] == k), None)
        if not x:
            self.s["steps"].append(x := {"k": k})
        x.update(n=name, state=state, note=note)
        self.save()
        log.info("%s: %s %s", name, state, note)

    def todo(self, t):
        if t not in self.s["todo"]:
            self.s["todo"].append(t)
            self.save()

    # ------------------------------------------------------------ Maschine
    async def machine(self, http):
        self.step("vm", "Home Assistant laden")
        there = await sh("qm", "config", VM, ok=False)
        if "name: raidpool-home" not in there:
            if "name: raidpool-neu" in there:   # Rest eines abgebrochenen Versuchs
                await sh("qm", "destroy", VM, "--purge")
            async with http.get(RELEASE) as r:
                r.raise_for_status()
                name, url, digest = pick(await r.json())
            tmp = Path("/var/tmp") / name
            await sh("curl", "-fL", "-C", "-", "--retry", "5", "-o", tmp, url)
            if digest and (await sh("sha256sum", tmp)).split()[0] != digest:
                tmp.unlink()
                raise RuntimeError("Das geladene Home Assistant OS ist beschädigt")
            await sh("unxz", "-f", tmp)
            img = tmp.with_suffix("")
            table = await sh("pvesm", "status", "--content", "images")
            pools = [x.split() for x in table.splitlines()[1:] if x.split()[2:3] == ["active"]]
            if not pools:
                raise RuntimeError("Proxmox meldet keinen Speicher für Maschinen: " + " ".join(table.split())[:200])
            pool = max(pools, key=lambda x: int(x[5]))
            mem = int(re.search(r"MemTotal:\s+(\d+)", Path("/proc/meminfo").read_text())[1]) // 1024
            z = sizes(mem, os.cpu_count() or 2, int(pool[5]) / 1048576)
            self.step("vm", "Home Assistant anlegen")
            await sh("qm", "create", VM, "--name", "raidpool-neu", "--ostype", "l26", "--machine", "q35", "--bios", "ovmf", "--cpu", "host", "--cores", z["cores"],
                     "--memory", z["ram"], "--balloon", "4096", "--agent", "1", "--onboot", "1", "--tablet", "0", "--scsihw", "virtio-scsi-single", "--net0", "virtio,bridge=vmbr0",
                     "--efidisk0", f"{pool[0]}:1,efitype=4m,pre-enrolled-keys=0", "--scsi0", f"{pool[0]}:0,import-from={img},discard=on,ssd=1,iothread=1", "--boot", "order=scsi0")
            await sh("qm", "disk", "resize", VM, "scsi0", f"{z['disk']}G")
            await sh("qm", "set", VM, "--name", "raidpool-home")   # erst jetzt vollständig
            img.unlink()
        if "running" not in await sh("qm", "status", VM):
            await sh("qm", "start", VM)
        self.step("vm", "Home Assistant läuft als eigene Maschine", "ok")

    async def address(self):
        for i in await self.nics():
            for a in i.get("ip-addresses", []):
                if i.get("name") not in ("lo", "docker0", "hassio") and not i.get("name", "").startswith("veth") and a["ip-address-type"] == "ipv4":
                    return a["ip-address"]
        return ""

    async def nics(self):
        try:
            return json.loads(await sh("qm", "guest", "cmd", VM, "network-get-interfaces"))
        except (RuntimeError, ValueError):
            return []

    async def wait(self, http):
        self.step("boot", "Home Assistant startet zum ersten Mal", note="Das dauert einige Minuten")
        for _ in range(240):
            if ip := await self.address():
                for port in (80, 8123):   # neuere Versionen antworten auf Port 80
                    try:
                        async with http.get(f"http://{ip}:{port}/api/onboarding", timeout=aiohttp.ClientTimeout(total=8)) as r:
                            if r.status == 200 and isinstance(await r.json(), list):
                                self.s["ha"] = f"http://{ip}" + ("" if port == 80 else f":{port}")
                                self.step("boot", "Home Assistant ist erreichbar", "ok", self.s["ha"])
                                return self.s["ha"]
                    except (aiohttp.ClientError, asyncio.TimeoutError, ValueError):
                        pass
            await asyncio.sleep(10)
        raise RuntimeError("Home Assistant antwortet nicht")

    # ------------------------------------------------------------ Einrichtung
    async def user(self, http, ha):
        """Legt den ersten Benutzer an und überspringt damit den Einrichtungsassistenten."""
        self.step("user", "Benutzer anlegen")
        me = ha + "/"
        async with http.get(ha + "/api/onboarding") as r:
            open_ = {x["step"] for x in await r.json() if not x["done"]}
        if "user" in open_:
            async with http.post(ha + "/api/onboarding/users", json={"client_id": me, "name": self.c["name"], "username": self.c["user"], "password": self.c["password"], "language": "de"}) as r:
                r.raise_for_status()
                code = (await r.json())["auth_code"]
        else:
            async with http.post(ha + "/auth/login_flow", json={"client_id": me, "handler": ["homeassistant", None], "redirect_uri": me}) as r:
                flow = (await r.json())["flow_id"]
            async with http.post(f"{ha}/auth/login_flow/{flow}", json={"client_id": me, "username": self.c["user"], "password": self.c["password"]}) as r:
                code = (await r.json()).get("result")
            if not code:
                raise RuntimeError("Die Anmeldung bei Home Assistant klappt nicht")
        async with http.post(ha + "/auth/token", data={"grant_type": "authorization_code", "code": code, "client_id": me}) as r:
            r.raise_for_status()
            token = (await r.json())["access_token"]
        head = {"Authorization": "Bearer " + token}
        for s, body in (("core_config", {}), ("analytics", {}), ("integration", {"client_id": me, "redirect_uri": me})):
            if s in open_:
                async with http.post(f"{ha}/api/onboarding/{s}", json=body, headers=head) as r:
                    if r.status not in (200, 403):
                        r.raise_for_status()
        self.step("user", "Benutzer angelegt", "ok", self.c["user"])
        return token

    async def apps(self, http, ha, token):
        async with http.ws_connect(ha.replace("http", "ws", 1) + "/api/websocket", heartbeat=30, max_msg_size=0) as ws:
            await ws.receive_json()
            await ws.send_json({"type": "auth", "access_token": token})
            if (await ws.receive_json()).get("type") != "auth_ok":
                raise RuntimeError("Home Assistant lehnt den Zugang ab")
            n = 0

            async def sup(endpoint, method="get", data=None, timeout=60):
                nonlocal n
                n += 1
                await ws.send_json({"id": n, "type": "supervisor/api", "endpoint": endpoint, "method": method, "timeout": timeout, **({"data": data} if data else {})})
                while True:
                    m = await ws.receive_json(timeout=timeout + 30)
                    if m.get("id") == n and m.get("type") == "result":
                        if not m["success"]:
                            raise RuntimeError(m["error"].get("message") or "Abgelehnt")
                        return m["result"]

            store = await sup("/store")
            have = {x.get("slug") for x in store.get("repositories", [])}
            for a in self.c["apps"]:
                if a.get("link"):
                    self.todo(f"{a['n']}: {a['todo']}")
                    continue
                k = "a-" + a["id"]
                if any(x["k"] == k and x["state"] == "ok" for x in self.s["steps"]):
                    continue
                self.step(k, a["n"], note="wird installiert")
                try:
                    if a["slug"].split("_")[0] not in have:
                        await sup("/store/repositories", "post", {"repository": a["repo"]}, 300)
                        have.add(a["slug"].split("_")[0])
                    if not any(x["slug"] == a["slug"] for x in (await sup("/addons")).get("addons", [])):
                        await sup(f"/store/addons/{a['slug']}/install", "post", timeout=3600)
                    if a["id"] == "cloudflared":
                        await sup(f"/addons/{a['slug']}/options", "post", {"options": {"external_hostname": self.c["domain"], "additional_hosts": []}})
                    if a["id"] in ("raidpool", "proxmox", "music", "jdownloader"):   # laufen ohne weitere Angaben
                        await sup(f"/addons/{a['slug']}/start", "post", timeout=600)
                    self.step(k, a["n"], "ok")
                    if a.get("todo"):
                        self.todo(f"{a['n']}: {a['todo']}")
                except (RuntimeError, asyncio.TimeoutError, TypeError) as e:   # eine App darf die übrigen nicht aufhalten
                    if ws.closed:
                        raise RuntimeError("Verbindung zu Home Assistant verloren") from None
                    self.step(k, a["n"], "bad", str(e)[:200])
        self.todo("Proxmox Manager: Zugang zu Proxmox eintragen")
        self.todo("RAIDPool: Festplatten der Maschine zuweisen und den Pool anlegen")
        if self.c["remote"] == "cloudflare":
            self.todo("Cloudflared: App starten und die Anmeldeseite aus dem Protokoll öffnen, danach Zwei-Faktor-Anmeldung einschalten")
        elif self.c["remote"] == "nabu":
            self.todo("Home Assistant Cloud: unter Einstellungen → Home Assistant Cloud anmelden")
        elif self.c["remote"] == "vpn":
            self.todo("VPN: WireGuard im Router einrichten")

    async def run(self):
        while not self.s["done"]:
            try:
                async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=None, connect=20)) as http:
                    self.s["error"] = ""
                    await self.machine(http)
                    ha = await self.wait(http)
                    if self.c["restore"]:
                        self.todo("Home Assistant öffnen und „Aus Backup wiederherstellen“ wählen. Danach sind Benutzer, Apps und Einstellungen wieder da")
                    else:
                        await self.apps(http, ha, await self.user(http, ha))
                self.s["done"] = True
                self.save()
                CFG.unlink(missing_ok=True)   # enthält das Passwort
            except Exception as e:
                log.exception("Einrichtung unterbrochen")
                self.s["error"] = (str(e) or type(e).__name__)[:300]
                self.save()
                await asyncio.sleep(30)

    def page(self, _):
        e, s = html.escape, self.s
        dot = {"ok": "#5fd08a", "bad": "#f0605e", "run": "#5aa2ff"}
        rows = "".join(f"<li><i style='background:{dot[x['state']]}'></i><b>{e(x['n'])}</b><small>{e(x['note'])}</small></li>" for x in s["steps"])
        todo = "".join(f"<li><i style='background:#ffb060'></i><span>{e(t)}</span></li>" for t in s["todo"])
        link = f"<a href='{e(s['ha'])}'>Home Assistant öffnen</a>" if s["ha"] and s["done"] else ""
        return web.Response(content_type="text/html", text=f"""<!doctype html><html lang=de><meta charset=utf-8><meta name=viewport content="width=device-width"><meta http-equiv=refresh content=5><title>RAIDPool Server</title>
<style>*{{box-sizing:border-box}}body{{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px;font:16px/1.4 Roboto,system-ui,sans-serif;color:#fff;background:radial-gradient(at 20% 10%,#27406f,transparent 55%),radial-gradient(at 85% 90%,#4a2d63,transparent 50%),#0b0f18}}main{{width:min(620px,100%);background:#0b0e14b3;border-radius:36px;padding:30px;box-shadow:inset 0 0 0 1px #ffffff1f}}h1{{font-size:27px;margin:0 0 4px}}h2{{font-size:17px;margin:24px 0 8px}}ul{{list-style:none;padding:0;margin:0;display:grid;gap:8px}}li{{background:#ffffff14;border-radius:24px;padding:12px 18px;display:flex;gap:12px;align-items:center}}i{{width:11px;height:11px;border-radius:50%;flex:none}}small,p{{color:#dcdee5}}small{{margin-left:auto;text-align:right}}a{{display:block;text-align:center;margin-top:24px;background:#5aa2ff;color:#111;padding:15px;border-radius:28px;font-weight:600;text-decoration:none}}.bad{{color:#ff9d9b}}</style>
<main><h1>{'Dein Server ist fertig' if s['done'] else 'Dein Server wird eingerichtet'}</h1><p>{'Proxmox erreichst du unter Port 8006 dieser Adresse.' if s['done'] else 'Du kannst die Seite schließen, es geht trotzdem weiter.'}</p>{f"<p class=bad>{e(s['error'])}. Neuer Versuch folgt automatisch.</p>" if s['error'] else ''}<ul>{rows}</ul>{f'<h2>Noch von dir zu erledigen</h2><ul>{todo}</ul>' if todo and s['done'] else ''}{link}</main>""")


async def main():
    job = Job(json.loads(CFG.read_text()))
    if shutil.which("hostnamectl"):
        await sh("systemctl", "enable", "--now", "avahi-daemon", ok=False)
        # Zusätzlicher Name im Netz, solange eingerichtet wird
        ip = (await sh("hostname", "-I")).split()
        if ip:
            job.alias = await asyncio.create_subprocess_exec("avahi-publish", "-a", "-R", "raidpoolos.local", ip[0]) if shutil.which("avahi-publish") else None
    app = web.Application()
    app.router.add_get("/", job.page)
    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    await web.TCPSite(runner, None, int(os.environ.get("RPS_PORT", "80"))).start()
    await job.run()
    await asyncio.sleep(24 * 3600)   # die Seite mit den offenen Punkten bleibt einen Tag stehen


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s", stream=sys.stdout)
    asyncio.run(main())
