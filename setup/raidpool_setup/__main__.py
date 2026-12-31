"""Webserver des Setups. Derselbe Ablauf erscheint am Bildschirm des Geräts und unter http://raidpoolos.local."""
import argparse
import asyncio
import hmac
import json
import logging
import os
import secrets
import time
from pathlib import Path

import aiohttp
from aiohttp import web

from . import VERSION, desktop, ha, net, proxmox, system
from .plan import Bad, check

HERE = Path(__file__).resolve().parents[1]
STEPS = {"desktop": [("disk", 2), ("load", 30), ("unpack", 14), ("configure", 4), ("packages", 36), ("boot", 6), ("windows", 8)], "server": [("load", 70), ("prepare", 25), ("handover", 5)]}


class Setup:
    def __init__(self, a):
        self.a = a
        self.catalog = json.loads((HERE / "catalog.json").read_text())
        self.owner = ""        # nur ein Gerät bedient das Setup
        self.seen = 0
        self.local = secrets.token_urlsafe(24)
        if a.token_file:
            with os.fdopen(os.open(a.token_file, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as fh:
                fh.write(self.local)
        self.logs, self.job, self.ha, self.fails = [], None, None, []
        self.p = {"state": "idle", "step": "", "text": "", "note": "", "pct": 0, "error": ""}
        self.run = system.Runner(a.demo, self.log)
        self.see = system.Runner(False, lambda t: None)
        self.net = net.Demo(a.offline) if a.demo else net.Net(self.see, self.catalog["base"]["mirrors"])

    def log(self, t):
        self.logs = [*self.logs[-400:], t]
        logging.info("%s", t)

    # ------------------------------------------------------------ Zugang
    @web.middleware
    async def guard(self, q, handler):
        # Andere Webseiten dürfen das Setup nicht fernsteuern: eigener Kopf und bekannter Name sind Pflicht
        host = (q.host or "").rsplit(":", 1)[0].strip("[]").lower()
        ok = host == "localhost" or host.endswith(".local") or all(c in "0123456789abcdef.:" for c in host)
        if not ok:
            # Im Hotspot führt jede Adresse hierher. Handys öffnen das Setup dadurch von selbst als Anmeldeseite
            if q.method == "GET" and self.net.ap and self.net.guest(q.remote):
                raise web.HTTPFound(f"http://{net.HOME}/")
            raise web.HTTPForbidden(text="Unbekannte Adresse")
        if q.path.startswith("/api/"):
            if q.headers.get("X-Setup") != "1":
                raise web.HTTPForbidden()
            if q.path != "/api/hello" and not self.mine(q):
                return web.json_response({"error": "Das Setup wird gerade an einem anderen Gerät bedient", "taken": True}, status=409)
        try:
            r = await handler(q)
        except (Bad, system.Failed) as e:
            r = web.json_response({"error": str(e)}, status=400)
        except (ValueError, TypeError, KeyError):
            r = web.json_response({"error": "Ungültige Angaben"}, status=400)
        r.headers["X-Frame-Options"], r.headers["Cache-Control"] = "DENY", "no-store"
        r.headers["Content-Security-Policy"] = "default-src 'self'; img-src 'self' data: http://raidpoolos.local; style-src 'self' 'unsafe-inline'"
        return r

    def mine(self, q):
        ok = bool(self.owner) and hmac.compare_digest(q.cookies.get("setup", ""), self.owner)
        if ok:
            self.seen = time.monotonic()
        return ok

    def release(self):
        """Fünf Minuten Stille geben die Bedienung wieder frei, etwa nach einer abgerissenen Verbindung. Nie während einer Installation."""
        if self.owner and time.monotonic() - self.seen > 300 and self.p["state"] not in ("run", "done"):
            self.owner = ""

    async def hello(self, q):
        """Wer zuerst auf „Los geht’s“ drückt, bedient. Nur ansehen genügt nicht, sonst sperrt der Bildschirm am Gerät alle anderen aus.
        Der Bildschirm am Gerät selbst kann die Bedienung jederzeit zurückholen."""
        d = await q.json()
        if not self.mine(q):
            self.release()
        here = hmac.compare_digest(str(d.get("local", "")), self.local)
        r = {"version": VERSION, "taken": bool(self.owner) and not self.mine(q), "here": here, "progress": self.p, "net": self.net.state(here)}
        if not self.owner or self.mine(q) or (d.get("take") and here):
            r.update(taken=False, facts=self.facts(), catalog={k: [x for x in v if not x.get("hidden")] if isinstance(v, list) else {"name": v["name"]} for k, v in self.catalog.items()})
            res = web.json_response(r)
            if not self.mine(q) and (d.get("claim") or d.get("take")):
                self.owner, self.seen = secrets.token_urlsafe(24), time.monotonic()
                res.set_cookie("setup", self.owner, httponly=True, samesite="Strict")
            return res
        return web.json_response(r)

    def facts(self):
        return {"ram": 16, "uefi": True, "secure": False, "virt": True, "battery": True} if self.a.demo else system.facts()

    async def disks(self, q=None):
        if self.a.demo:
            l = [{"path": "/dev/nvme0n1", "name": "Samsung SSD 990 PRO 1TB", "size": 1000204886016, "usb": False, "ssd": True, "found": ["Windows"], "serial": "4F2K"},
                 {"path": "/dev/sda", "name": "Portable SSD T7", "size": 500107862016, "usb": True, "ssd": True, "found": [], "serial": "91QX"}]
        else:
            l = await system.disks(self.see)
        return web.json_response(l) if q else l

    async def netstate(self, q):
        return web.json_response(self.net.state())

    async def wifi(self, q):
        d = await q.json()
        name, pw = str(d.get("name", "")), str(d.get("password", ""))
        if not 0 < len(name.encode()) <= 32 or (pw and not 8 <= len(pw) <= 63) or any(ord(c) < 32 for c in pw + name):
            raise Bad("Ein WLAN-Passwort hat 8 bis 63 Zeichen")
        if self.net.busy or (self.job and not self.job.done()):
            raise Bad("Bitte einen Moment warten")
        moved = self.net.ap and (self.net.guest(q.remote) or self.a.demo)
        self.net.busy = True
        self.joining = asyncio.create_task(self.net.join(name, pw))
        if moved:   # das Handy verliert jetzt die Verbindung und kommt mit neuer Adresse zurück
            self.owner = ""
        return web.json_response({"ok": True, "moved": moved})

    async def qr(self, q):
        try:
            import qrcode
            import qrcode.image.svg
        except ImportError:
            raise web.HTTPNotFound() from None
        i = qrcode.make(f"WIFI:T:WPA;S:{net.SSID};P:{net.KEY};;", image_factory=qrcode.image.svg.SvgPathImage, border=2)
        return web.Response(body=i.to_string(), content_type="image/svg+xml")

    async def connect(self, q):
        d, now = await q.json(), time.time()
        if self.a.demo:
            self.ha = {"url": "https://ha.example.com", "user": str(d.get("user") or "max"), "name": "Max", "admin": True, "refresh": "probe"}
            return web.json_response({k: self.ha[k] for k in ("url", "user", "name", "admin")})
        self.fails = [t for t in self.fails if t > now - 300]
        if len(self.fails) >= 4:   # Home Assistant sperrt sonst die Adresse des ganzen Haushalts
            raise Bad("Zu viele Versuche. Bitte warte ein paar Minuten")
        async with aiohttp.ClientSession(timeout=aiohttp.ClientTimeout(total=25)) as http:
            try:
                r = await ha.login(http, desktop.CLIENT, d.get("url"), str(d.get("user", ""))[:200], str(d.get("password", ""))[:1000], d.get("flow", ""), str(d.get("code", ""))[:20])
            except Bad as e:
                if "stimmt nicht" in str(e):
                    self.fails.append(now)
                raise
        if "flow" in r:
            return web.json_response({"flow": r["flow"]})
        self.ha = r
        return web.json_response({k: r[k] for k in ("url", "user", "name", "admin")})

    # ------------------------------------------------------------ Installation
    def step(self, k=None, text=None, note=None, share=None):
        p = self.p
        if k:
            p.update(step=k, text=text, note=note or "")
            share = 0
        elif note is not None:
            p["note"] = note
        if share is not None:
            l = STEPS[self.mode]
            i = [x[0] for x in l].index(p["step"])
            p["pct"] = round(sum(x[1] for x in l[:i]) + l[i][1] * min(share, 1))

    async def start(self, q):
        if self.job and not self.job.done():
            raise Bad("Die Installation läuft schon")
        d = await q.json()
        f = self.facts()
        plan = check({**d, "ha": self.ha if d.get("mode") == "desktop" and d.get("link") else None}, await self.disks(), self.catalog, f["ram"])
        if plan["mode"] == "server" and f["secure"]:
            raise Bad("Bitte Secure Boot im BIOS ausschalten. Sonst lässt sich der Proxmox-Installer nicht vom Stick aus starten")
        if plan["mode"] == "server" and not self.net.lan:
            raise Bad("Ein Server braucht ein Netzwerkkabel. Bitte einstecken und noch einmal versuchen")
        if not self.net.online:
            raise Bad("Gerade besteht keine Verbindung zum Internet")
        if plan["mode"] == "desktop" and not f["uefi"]:
            raise Bad("Bitte den Stick im UEFI-Modus starten")
        if plan.get("windows") and not f["virt"]:
            raise Bad("Für Windows muss im BIOS die Virtualisierung (VT-x oder AMD-V) eingeschaltet sein")
        self.mode = plan["mode"]
        self.p.update(state="run", error="", pct=0)
        self.job = asyncio.create_task(self.work(plan))
        return web.json_response({"ok": True})

    async def work(self, plan):
        m = desktop if plan["mode"] == "desktop" else proxmox
        try:
            if self.a.demo and self.a.slow:
                for k, _ in STEPS[self.mode]:
                    self.step(k, {"disk": "Datenträger vorbereiten", "load": "System laden", "unpack": "System auspacken", "configure": "System einrichten", "packages": "RAIDPool und Programme installieren", "boot": "Startvorgang einrichten", "windows": "Windows 11 laden", "prepare": "Antworten beilegen", "handover": "Installer starten"}[k])
                    for i in range(10):
                        self.step(share=i / 10)
                        await asyncio.sleep(self.a.slow)
            await m.install(plan, self.run, self.step, self.catalog)
            self.p.update(state="done", pct=100)
            if m is proxmox and not self.a.demo:
                await asyncio.sleep(8)   # damit die Seite den Hinweis noch zeigt
                await proxmox.handover(self.run)
        except Exception as e:
            logging.exception("Installation abgebrochen")
            self.p.update(state="error", error=str(e) or type(e).__name__)
            await m.clean(self.run)

    async def progress(self, q):
        return web.json_response(self.p)

    async def protocol(self, q):
        return web.Response(text="\n".join(self.logs))

    async def reboot(self, q):
        if self.p["state"] != "done":
            raise Bad("Die Installation ist noch nicht fertig")
        await self.run("systemctl", "reboot")
        return web.json_response({"ok": True})

    async def page(self, q):
        name = q.match_info.get("name") or "index.html"
        f = (HERE / "web" / name).resolve()
        if f.parent != (HERE / "web").resolve() or not f.is_file():
            raise web.HTTPNotFound()
        return web.FileResponse(f)

    def app(self):
        app = web.Application(middlewares=[self.guard], client_max_size=200_000)
        async def life(_):
            t = asyncio.create_task(self.net.watch())
            yield
            t.cancel()
        app.cleanup_ctx.append(life)
        r = app.router
        r.add_post("/api/hello", self.hello)
        r.add_get("/api/disks", self.disks)
        r.add_get("/api/net", self.netstate)
        r.add_post("/api/wifi", self.wifi)
        r.add_post("/api/connect", self.connect)
        r.add_post("/api/start", self.start)
        r.add_get("/api/progress", self.progress)
        r.add_get("/api/log", self.protocol)
        r.add_post("/api/reboot", self.reboot)
        r.add_get("/qr.svg", self.qr)
        r.add_get("/", self.page)
        r.add_get("/{name}", self.page)
        return app


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--port", type=int, default=80)
    a.add_argument("--token-file", default="")
    a.add_argument("--demo", action="store_true", help="Probelauf: verändert nichts")
    a.add_argument("--offline", action="store_true")
    a.add_argument("--slow", type=float, default=0)
    a = a.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s")
    web.run_app(Setup(a).app(), port=a.port, access_log=None, print=None)


if __name__ == "__main__":
    main()
