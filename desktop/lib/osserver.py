#!/usr/bin/env python3
"""Startseite auf dem Gerät selbst. Es ist dieselbe wie auf dem Server, dazu kommen Programme, Fenster, Akku, WLAN und Windows.
Sie läuft als Dienst des angemeldeten Benutzers und ist nur von diesem Gerät aus erreichbar."""
import asyncio
import hmac
import json
import logging
import mimetypes
import os
import re
import secrets
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os"
os.environ.setdefault("RPS_DATA", str(HOME / "start"))
os.environ.setdefault("RPS_PORT", "8790")
os.environ.setdefault("RPS_INFO_PORT", "8791")
sys.path.insert(0, os.environ.get("RPOS_START", "/usr/lib/raidpool-os/start"))
from aiohttp import web  # noqa: E402

import server  # noqa: E402  (die Startseite)

CONFIG = Path(os.environ.get("RPOS_CONFIG", "/etc/raidpool-os/config.json"))
BASE = f"http://localhost:{server.PORT}"
site = web.TCPSite
web.TCPSite = lambda runner, _host, port, **k: site(runner, "127.0.0.1", port, **k)


def secret(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        fh.write(value)


def read(path, d=None):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return {} if d is None else d


async def sh(*cmd, timeout=12):
    try:
        p = await asyncio.create_subprocess_exec(*cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
        return p.returncode, (await asyncio.wait_for(p.communicate(), timeout))[0].decode(errors="replace")
    except (OSError, asyncio.TimeoutError):
        return 1, ""


def gio():
    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gio, GLib, Gtk
    return Gio, GLib, Gtk


HIDE = {"raidpool-start.desktop", "org.gnome.Nautilus.desktop", "org.gnome.Settings.desktop"}


class Desk:
    def __init__(self):
        self.icons, self.theme = {}, None

    def shell(self, method, arg=None):
        Gio, GLib, _ = gio()
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
        r = bus.call_sync("org.raidpool.Shell", "/org/raidpool/Shell", "org.raidpool.Shell", method, None if arg is None else GLib.Variant("(t)", (arg,)), None, Gio.DBusCallFlags.NO_AUTO_START, 3000, None)
        return r.unpack()

    def apps(self):
        Gio, _, _ = gio()
        out = []
        for a in Gio.AppInfo.get_all():
            i = a.get_id()
            if not i or i in HIDE or not a.should_show():
                continue
            self.icons[i] = a.get_icon()
            out.append({"id": i, "n": a.get_display_name(), "s": a.get_description() or "", "k": (a.get_categories() or "").strip(";").split(";")[0],
                        "i": a.get_string("X-RAIDPool-Icon") or "", "c": a.get_string("X-RAIDPool-Color") or ""})
        return sorted(out, key=lambda x: x["n"].lower())

    def icon(self, i):
        Gio, _, Gtk = gio()
        if i not in self.icons:
            self.apps()
        if not self.theme:   # ohne Verbindung zum Bildschirm, der Dienst kann vor ihm starten
            self.theme = Gtk.IconTheme.new()
            self.theme.set_custom_theme(Gio.Settings.new("org.gnome.desktop.interface").get_string("icon-theme"))
        g = self.icons.get(i)
        info = g and self.theme.lookup_by_gicon(g, 128, Gtk.IconLookupFlags.FORCE_SVG)
        f = info and info.get_filename()
        return f if f and os.path.isfile(f) else None

    def launch(self, i):
        Gio, _, _ = gio()
        a = Gio.DesktopAppInfo.new(i)
        if not a:
            raise ValueError("Das Programm gibt es nicht mehr")
        a.launch([], None)


async def state():
    out = {"battery": None, "charging": False}
    ps = Path("/sys/class/power_supply")
    for b in ps.glob("BAT*") if ps.is_dir() else []:
        try:
            out.update(battery=int((b / "capacity").read_text()), charging=(b / "status").read_text().strip() in ("Charging", "Full", "Not charging"))
        except (OSError, ValueError):
            pass
    (_, net), (_, vol) = await asyncio.gather(sh("nmcli", "-t", "-f", "TYPE,STATE,CONNECTION", "device"), sh("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"))
    on = [x.split(":", 2) for x in net.splitlines() if ":connected:" in x and x.split(":")[0] in ("wifi", "ethernet")]
    out["net"] = {"kind": on[0][0], "name": on[0][2].replace("\\:", ":")} if on else None
    m = re.search(r"([\d.]+)( \[MUTED\])?", vol)
    out["volume"], out["mute"] = (round(float(m[1]) * 100), bool(m[2])) if m else (None, False)
    return out


POWER = {"lock": ["loginctl", "lock-session"], "sleep": ["systemctl", "suspend"], "logout": ["gnome-session-quit", "--logout", "--no-prompt"],
         "restart": ["systemctl", "reboot"], "off": ["systemctl", "poweroff"]}


class OsStart(server.Start):
    def __init__(self):
        HOME.mkdir(parents=True, exist_ok=True)
        HOME.chmod(0o700)
        url = read(CONFIG).get("ha", "") or read(HOME / "own.json").get("ha", "")
        secret(server.DATA / "options.json", json.dumps({"public_url": BASE, "ha_url": url, "ha_internal_url": url or "http://127.0.0.1:9"}))
        super().__init__()
        self.desk = Desk()
        key = HOME / "key"
        if not key.exists():
            secret(key, secrets.token_urlsafe(32))
        self.key = key.read_text()
        if r := read(HOME / "enroll.json").get("refresh"):   # Anmeldung aus dem Setup einmalig übernehmen
            secret(HOME / "first-cookie", self.sessions.create(r))
            (HOME / "enroll.json").unlink()

    @web.middleware
    async def guard(self, q, handler):
        if (q.host or "") != f"localhost:{server.PORT}":   # auch andere Namen für dieses Gerät sind fremd
            raise web.HTTPForbidden(text="Unbekannte Adresse")
        if q.path.startswith("/x/os/"):
            if not hmac.compare_digest(q.cookies.get("rpos", ""), self.key):
                raise web.HTTPForbidden(text="Nur in RAIDPool OS verfügbar")
            if q.method != "GET" and not self.same(q):
                raise web.HTTPForbidden(text="Anfrage von einer fremden Seite abgelehnt")
            try:
                return await self.os(q, q.path[6:])
            except (ValueError, KeyError, TypeError) as e:
                return web.json_response({"error": str(e)}, status=400)
            except web.HTTPException:
                raise
            except Exception as e:
                logging.warning("%s: %s", q.path, e)
                return web.json_response({"error": "Das hat nicht geklappt"}, status=500)
        if q.path in ("/", "/index.html") and q.method == "GET":
            t = (server.WEB / "index.html").read_text().replace("</body>", '<script type="module" src="/js/os.js"></script></body>')
            return web.Response(text=t, content_type="text/html", headers={"Cache-Control": "no-cache"})
        if q.path in ("/js/os.js", "/os.css"):
            return web.FileResponse(HERE.parent / "web" / q.path.rsplit("/", 1)[-1], headers={"Cache-Control": "no-cache"})
        return await server.Start.guard(self, q, handler)

    async def os(self, q, path):
        job = asyncio.to_thread
        if q.method == "GET":
            if path == "state":
                return web.json_response(await state())
            if path == "windows":
                return web.json_response(json.loads((await job(self.desk.shell, "List"))[0]))
            if path == "apps":
                return web.json_response(await job(self.desk.apps))
            if path == "icon":
                f = self.desk.icon(q.query.get("id", ""))   # GTK gehört in den Hauptfaden
                if not f:
                    raise web.HTTPNotFound()
                return web.FileResponse(f, headers={"Cache-Control": "max-age=86400", "Content-Type": mimetypes.guess_type(f)[0] or "image/png", "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'"})
            if path == "vm":
                return web.json_response(json.loads((await sh("raidpool-windows", "status"))[1] or '{"state":"none"}'))
        else:
            d = await q.json()
            if path == "launch":
                await job(self.desk.launch, str(d["id"]))
            elif path == "window":
                m = {"activate": "Activate", "minimize": "Minimize", "close": "Close"}[d["do"]]
                await job(self.desk.shell, m, int(d["id"]))
            elif path == "home":
                await job(self.desk.shell, "Home")
            elif path == "volume":
                await sh("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{max(0, min(100, int(d['v'])))}%")
            elif path == "power":
                await sh(*POWER[d["do"]])
            elif path == "vm":
                if d["do"] not in ("install", "start", "stop"):
                    raise ValueError("Unbekannter Befehl")
                await asyncio.create_subprocess_exec("systemd-run", "--user", "--collect", "raidpool-windows", d["do"])
            elif path == "link":   # später mit einem Server verbinden; der Dienst startet mit der neuen Adresse neu
                u = server.urlsplit(str(d["url"]).strip())
                if u.scheme not in ("http", "https") or not u.hostname or u.username:
                    raise ValueError("Bitte eine Adresse wie https://ha.example.com eingeben")
                secret(HOME / "own.json", json.dumps({"ha": f"{u.scheme}://{u.netloc}"}))
                asyncio.get_running_loop().call_later(1, os.kill, os.getpid(), 15)
            elif path == "settings":
                await asyncio.create_subprocess_exec("gnome-control-center", *([d["p"]] if d.get("p") in ("wifi", "power", "sound", "display", "bluetooth") else []))
            else:
                raise web.HTTPNotFound()
            return web.json_response({"ok": True})
        raise web.HTTPNotFound()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    asyncio.run(OsStart().run())
