#!/usr/bin/env python3
"""Startseite auf dem Gerät selbst. Es ist dieselbe wie auf dem Server, dazu kommen Programme, Fenster, Akku, WLAN und Windows.
Sie läuft als Dienst des angemeldeten Benutzers und ist nur von diesem Gerät aus erreichbar."""
import asyncio
import functools
import getpass
import hashlib
import hmac
import json
import logging
import mimetypes
import os
import pwd
import re
import secrets
import subprocess
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os"
os.environ.setdefault("RPS_DATA", str(HOME / "start"))
os.environ.setdefault("RPS_PORT", "8790")
os.environ.setdefault("RPS_INFO_PORT", "8791")
sys.path.insert(0, os.environ.get("RPOS_START", "/usr/lib/raidpool-os/start"))
import aiohttp  # noqa: E402
from aiohttp import web  # noqa: E402

import server  # noqa: E402  (die Startseite)

sys.path.insert(0, str(HERE))
from face import DIR as FACES, STATE as FACE, cams  # noqa: E402
import screen  # noqa: E402
import claude  # noqa: E402
import geraete  # noqa: E402
from kalender import Kalender  # noqa: E402
from post import Post  # noqa: E402
from werk import Werk  # noqa: E402
import kleid  # noqa: E402
from nebenan import Nebenan  # noqa: E402
import schnell  # noqa: E402
import vms  # noqa: E402
from pc import Pc  # noqa: E402
from stand import ID, stands  # noqa: E402
from start import start  # noqa: E402
from store import Store  # noqa: E402

CONFIG = Path(os.environ.get("RPOS_CONFIG", "/etc/raidpool-os/config.json"))
BASE = f"http://localhost:{server.PORT}"
site = web.TCPSite
web.TCPSite = lambda runner, _host, port, **k: site(runner, "127.0.0.1", port, **k)


async def _named(_session, _ctx, p):
    """Die Startseite reicht Seiten aus Home Assistant unter ihrer eigenen Adresse durch. Auf dem Server geht das, vom Laptop aus
    steht ein Vermittler davor (nginx, Cloudflare), und der nimmt nur Anfragen an, die Home Assistant beim richtigen Namen nennen."""
    if p.url.host in ("localhost", "127.0.0.1"):
        return
    if p.headers.get("Host") == urlsplit(BASE).netloc:
        del p.headers["Host"]   # dann gilt der Name aus der Adresse
    if p.headers.get("Origin") == BASE:
        p.headers["Origin"] = str(p.url.origin())
    if p.headers.get("Referer", "").startswith(BASE):
        p.headers["Referer"] = str(p.url.origin()) + p.headers["Referer"][len(BASE):]


_trace = aiohttp.TraceConfig()
_trace.on_request_start.append(_named)
aiohttp.ClientSession = functools.partial(aiohttp.ClientSession, trace_configs=[_trace])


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


HIDE = {"whatsapp-linux-installer.desktop", "raidpool-start.desktop", "org.gnome.Nautilus.desktop", "org.gnome.Settings.desktop"}


def built():
    try:
        return (HERE.parent / "version").read_text().strip()
    except OSError:
        return ""


def updates():
    """Gefundene Updates und, falls gerade installiert wird, der Fortschritt."""
    r = {**read("/var/lib/raidpool-os/updates.json", {"at": 0, "list": []}), "job": read("/run/raidpool-update.json", {"state": ""})}
    r["job"]["reboot"] = os.path.exists("/run/reboot-required")
    r["stands"] = stands()
    return r


async def hello():
    """Womit man sich hier außer mit dem Passwort anmelden kann."""
    me, job = getpass.getuser(), read(FACE, {"state": ""})
    if job.get("state") == "run" and time.time() - job.get("at", 0) > 90:
        job = {"state": ""}
    _, fp = await sh("gdbus", "call", "--system", "-d", "net.reactivated.Fprint", "-o", "/net/reactivated/Fprint/Manager", "-m", "net.reactivated.Fprint.Manager.GetDevices")
    fingers = (await sh("fprintd-list", me))[1] if "Device/" in fp else ""
    every = await asyncio.to_thread(cams, True)
    # Die eingebaute Intel-Kamera (IPU6) meldet Dutzende rohe Anschlüsse statt eines Bildes. Gezeigt wird sie einmal und mit Klartext
    roh = [c for c in every if c["name"].lower().startswith(("ipu6", "ipu7", "intel ipu")) and not c["usb"]]
    every = [c for c in every if c not in roh] + ([{**roh[0], "name": "Eingebaute Intel-Kamera", "fm": [], "ir": False, "roh": True}] if roh else [])
    return {"cams": [{"n": c["name"], "ext": c["ext"]} for c in every if c["ir"]], "seen": [{"n": c["name"], "id": c["usb"], "fm": c["fm"], "ir": c["ir"], "roh": bool(c.get("roh"))} for c in every], "readers": geraete.fingers(), "driver": read("/run/raidpool-add-finger.json", {"state": ""})["state"], "face": read(FACES / f"{me}.cams", []), "job": job, "finger": "Device/" in fp, "fingers": len(re.findall(r"^\s*- #\d", fingers, re.M))}


def report():
    """Bericht zum Kopieren, wenn etwas nicht erkannt wird. Ohne Zugangsdaten und Seriennummern."""
    import mcp
    rows = "\n".join(f"{c['dev']} {c['name']} {c['usb'] or 'ohne USB'} {' '.join(c['fm'])}{' IR' if c['ir'] else ''}{' extern' if c['ext'] else ''}" for c in cams(True))
    log = mcp.out("journalctl", "-b", "--no-pager", "-o", "short", "-n", "40", "-u", "raidpool-face@*")
    tube = mcp.out("journalctl", "--user", "-b", "--no-pager", "-o", "short", "-n", "40", "_COMM=raidpool-progra")   # Linux kürzt Namen auf 15 Zeichen
    film = mcp.out(sys.executable, "-c", "import gi;gi.require_version('Gst','1.0');from gi.repository import Gst;Gst.init(None);print(' '.join(sorted(f.get_name() for f in Gst.ElementFactory.list_get_elements(Gst.ELEMENT_FACTORY_TYPE_DECODER,Gst.Rank.MARGINAL) if 'Hardware' in (f.get_metadata('klass') or ''))) or 'keine')")
    keys = " | ".join(mcp.out("gsettings", "get", "org.gnome.desktop.input-sources", k) for k in ("sources", "mru-sources", "xkb-options")) + " | " + mcp.out("grep", "^XKB", "/etc/default/keyboard")
    return mcp.clean(f"{mcp.device()}\n\n## Tastatur\n{keys}\n\n## Video in Hardware\n{film}\n\n## Kameras im Einzelnen\n{rows or 'nichts gefunden'}\n\n## Gesicht\n{json.dumps(read(FACE, {}), ensure_ascii=False)}\n{log}\n\n## YouTube\n{tube}")[-60000:]


def browser():
    """Chrome einmalig als Standard setzen. Wer später einen anderen wählt, behält ihn."""
    done = HOME / "browser"
    if done.exists() or not Path("/usr/share/applications/google-chrome.desktop").exists():
        return
    try:
        subprocess.run(["xdg-settings", "set", "default-web-browser", "google-chrome.desktop"], timeout=20, check=True, env={**os.environ, "XDG_CURRENT_DESKTOP": "GNOME"})
        done.touch()
    except (OSError, subprocess.SubprocessError) as e:
        logging.warning("Standardbrowser: %s", e)


def play(url, name, cookie, rest=(), at=0):
    """Video in einem eigenen Fenster öffnen. Der Zugang steht in einer Datei, die nur der Benutzer lesen kann, nie auf der Kommandozeile."""
    alle = [(str(x.get("url")), str(x.get("name") or "Video")[:200], str(x.get("merk") or "")[:120]) for x in rest] or [(url, name, "")]
    if any(not u.startswith(("/pc/", "/api/hassio_ingress/")) or re.search(r"[\x00-\x1f]", u + n + cookie) for u, n, _ in alle):
        raise ValueError("Dieses Video lässt sich nicht öffnen")
    conf = Path(os.environ.get("XDG_RUNTIME_DIR") or HOME) / f"raidpool-player-{secrets.token_hex(4)}.conf"
    for old in conf.parent.glob("raidpool-player-*.*"):
        if time.time() - old.stat().st_mtime > 60:
            old.unlink(missing_ok=True)
    quote = lambda v: f"%{len(v.encode())}%{v}"  # noqa: E731
    secret(conf, f"http-header-fields-append={quote('Cookie: ' + cookie)}\n" + ("" if rest else f"force-media-title={quote(name[:200])}\n"))
    liste = []
    if rest:   # mit Nachbarn: Der Player kann dann vor und zurück
        f = conf.with_suffix(".json")
        secret(f, json.dumps({"i": max(0, min(int(at), len(alle) - 1)), "l": [{"name": n, "pfad": BASE + u, **({"merk": m} if m else {})} for u, n, m in alle]}))
        liste = [f"--liste={f}"]
    start(sys.executable, str(HERE / "player.py"), f"--conf={conf}", *liste, BASE + url)


LOGIN = Path("/var/lib/raidpool-os/bild")
LOADS = Path(os.environ.get("XDG_RUNTIME_DIR") or HOME) / "raidpool-downloads.json"   # schreibt view.py


def keyboard():
    """GNOME merkt sich beim ersten Anmelden manchmal die US-Belegung der Grundlage. Es gilt, was beim Einrichten eingestellt wurde."""
    done = HOME / "tastatur"
    try:
        want = re.search(r'^XKBLAYOUT="?([a-z]{2,3})', Path("/etc/default/keyboard").read_text(), re.M)[1]
        if want == "us":
            return
        get = subprocess.run(["gsettings", "get", "org.gnome.desktop.input-sources", "sources"], capture_output=True, text=True, timeout=10, check=True).stdout
        have = re.findall(r"'xkb', '([^']+)'", get)
        # Die Sitzung der Grundlage stellt beim Anmelden auf US um. Steht die eigene Belegung gar nicht mehr in der Liste, war das keine Wahl des Benutzers
        if done.exists() and want in [x.split("+")[0] for x in have]:
            return
        if not have or have[0].split("+")[0] == "us":   # eine zweite Belegung bleibt als Auswahl erhalten
            l = [want, *[x for x in have if x.split("+")[0] not in (want, "us")]]
            subprocess.run(["gsettings", "set", "org.gnome.desktop.input-sources", "sources", "[" + ", ".join(f"('xkb', '{x}')" for x in l) + "]"], timeout=10, check=True)
        done.touch()
    except (OSError, TypeError, subprocess.SubprocessError) as e:
        logging.warning("Tastatur: %s", e)


def origin(f, cmd):
    """Woher ein Programm stammt: Flatpak, Snap, Web-App aus dem Browser, selbst geladen oder ein normales Paket."""
    if "/flatpak/" in f:
        return "Flatpak"
    if "/snapd/" in f or "/snap/" in f:
        return "Snap"
    if "--app-id=" in cmd or re.search(r"--app=https?:", cmd):
        return "Web-App"
    return "Selbst geladen" if f.startswith(str(Path.home())) else "Paket"


def seek(q, most=6, sec=.6):
    """Eigene Dateien und Ordner nach Namen suchen. Verstecktes bleibt außen vor, nach kurzer Zeit ist Schluss."""
    words, end, hits = q.lower().split(), time.monotonic() + sec, []
    level = [str(Path.home())]
    for _ in range(7):   # Ebene für Ebene, Naheliegendes zuerst
        below = []
        for d in level:
            if time.monotonic() > end or not words:
                return hits
            try:
                with os.scandir(d) as it:
                    for x in it:
                        if x.name.startswith(".") or x.name == "node_modules":
                            continue
                        folder = x.is_dir(follow_symlinks=False)
                        if all(w in x.name.lower() for w in words):
                            hits.append({"n": x.name, "d": os.path.relpath(d, Path.home()).replace("./", "").strip("."), "u": Path(x.path).as_uri(), "dir": folder})
                            if len(hits) >= most:
                                return hits
                        if folder:
                            below.append(x.path)
            except OSError:
                pass
        level = below
    return hits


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
                        "i": a.get_string("X-RAIDPool-Icon") or "", "c": a.get_string("X-RAIDPool-Color") or "", "q": origin(a.get_filename() or "", a.get_commandline() or "")})
        return sorted(out, key=lambda x: x["n"].lower())

    def icon(self, i):
        Gio, _, Gtk = gio()
        if i not in self.icons:
            self.apps()
        if not self.theme:   # ohne Verbindung zum Bildschirm, der Dienst kann vor ihm starten
            self.theme = Gtk.IconTheme.new()
            self.theme.set_custom_theme(Gio.Settings.new("org.gnome.desktop.interface").get_string("icon-theme"))
        if i not in self.icons:   # in der Liste versteckt, das offene Fenster braucht trotzdem ein Symbol
            try:
                self.icons[i] = Gio.DesktopAppInfo.new(i).get_icon()
            except (TypeError, AttributeError):
                self.icons[i] = None
        g = self.icons.get(i)
        info = g and self.theme.lookup_by_gicon(g, 128, Gtk.IconLookupFlags.FORCE_SVG)
        f = info and info.get_filename()
        return f if f and os.path.isfile(f) else None

    def launch(self, i, arg=""):
        Gio, _, _ = gio()
        a = Gio.DesktopAppInfo.new(i)
        if not a:
            raise ValueError("Das Programm gibt es nicht mehr")
        if "chrome" in i.lower():
            kleid.chrome()
        start("gio", "launch", a.get_filename(), *([arg] if arg.startswith("rp:") else []))


async def state():
    out = {"battery": None, "charging": False, "user": pwd.getpwuid(os.getuid()).pw_gecos.split(",")[0] or getpass.getuser()}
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


# Lädt der Zusatz nicht, weil dieser Dienst nach einem Update gerade neu startet, wartet die Seite auf ihn und lädt noch einmal
BOOT = """<script type="module">import("/js/os.js").then(()=>sessionStorage.removeItem("rpboot")).catch(async(e)=>{console.error(e);const n=+sessionStorage.getItem("rpboot")||0;if(n>4)return;sessionStorage.setItem("rpboot",n+1);
for(;;){await new Promise(r=>setTimeout(r,900+n*2000));try{if((await fetch("/js/os.js",{cache:"no-store"})).ok)break}catch{}}location.reload()})</script>"""
NOCACHE = """self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", (e) => e.waitUntil(caches.keys().then((k) => Promise.all(k.filter((x) => x !== "show" && x !== "bild").map((x) => caches.delete(x)))).then(() => self.clients.claim())));"""


class OsStart(server.Start):
    apart = True   # die Google-Anmeldung läuft in Chrome, siehe tube.py

    def __init__(self):
        HOME.mkdir(parents=True, exist_ok=True)
        HOME.chmod(0o700)
        url = read(CONFIG).get("ha", "") or read(HOME / "own.json").get("ha", "")
        secret(server.DATA / "options.json", json.dumps({"public_url": BASE, "ha_url": url, "ha_internal_url": url or "http://127.0.0.1:9"}))
        super().__init__()
        self.desk, self.store, self.pc = Desk(), Store(), Pc()
        self.asked, self.stand, self.allein = False, {"rev": 0}, {"tube": "nur-hier", "boss": True}
        self.kal = Kalender(self, HOME / "kalender.json", (server.Gone,))
        self.werk = Werk(self, HOME / "werk.json", (server.Gone,))
        self.post = Post(self, HOME / "mail", (server.Gone,))
        self.version = built()
        key = HOME / "key"
        if not key.exists():
            secret(key, secrets.token_urlsafe(32))
        browser()
        keyboard()
        self.key = key.read_text()
        self.jd = Nebenan(server.PORT + 3, BASE, self.key.strip())
        if r := read(HOME / "enroll.json").get("refresh"):   # Anmeldung aus dem Setup einmalig übernehmen
            secret(HOME / "first-cookie", self.sessions.create(r))
            (HOME / "enroll.json").unlink()

    def paired(self):
        return bool(read(Path.home() / ".config/raidpool/settings.json").get("token"))

    def pair(self, d):
        """RAIDPool-Dateimanager mit dem Server verbinden. Den Code holt die Startseite mit der Anmeldung des Benutzers."""
        sys.path.insert(0, "/usr/lib/raidpool")
        from raidpool_linux import conn
        code = str(d["code"])
        if not re.fullmatch(r"\d{6}", code):
            raise ValueError("Ungültiger Code")
        last = ValueError("RAIDPool ist im Heimnetz nicht zu finden")
        for f in conn.discover():
            try:
                j = conn.pair(f["url"], code, os.uname().nodename)
            except (OSError, ValueError) as e:
                last = e
                continue
            conn.Settings().set(token=j["token"], id=j.get("id"), server=j.get("server"), local=f["url"], public=f.get("public") or "", name=os.uname().nodename)
            return
        raise last

    @web.middleware
    async def guard(self, q, handler):
        if (q.host or "") != f"localhost:{server.PORT}":   # auch andere Namen für dieses Gerät sind fremd
            raise web.HTTPForbidden(text="Unbekannte Adresse")
        if q.path == "/x/os/avatar":
            return await self.avatar(q)
        if q.path.startswith(("/x/os/", "/pc/")):
            if not hmac.compare_digest(q.cookies.get("rpos", ""), self.key):
                raise web.HTTPForbidden(text="Nur in RAIDPool OS verfügbar")
            if q.method != "GET" and not self.same(q):
                raise web.HTTPForbidden(text="Anfrage von einer fremden Seite abgelehnt")
            try:
                return await (self.pc.answer(q) if q.path.startswith("/pc/") else self.os(q, q.path[6:]))
            except (ValueError, KeyError, TypeError) as e:
                return web.json_response({"error": str(e)}, status=400)
            except web.HTTPException:
                raise
            except Exception as e:
                logging.warning("%s: %s", q.path, e)
                return web.json_response({"error": "Das hat nicht geklappt"}, status=500)
        if q.path == "/sw.js":   # die Startseite liegt hier auf demselben Gerät. Ein Zwischenspeicher würde nach Updates nur die alte Fassung zeigen
            return web.Response(text=NOCACHE, content_type="text/javascript", headers={"Cache-Control": "no-store"})
        if q.path == "/x/me" and self.sessions.get(q.cookies.get(self.cookie)):
            self.asked = False   # angemeldet. Nach einem Abmelden bleibt der Laptop wieder ohne Server nutzbar
        elif q.path == "/x/me" and not self.asked:
            # Ohne Anmeldung am Server bleibt der Laptop voll nutzbar. Der Anmeldebildschirm kommt erst auf Wunsch
            return web.json_response({"in": False, "ha": self.o["ha"], "version": server.VERSION, "ready": False}, headers={"Cache-Control": "no-store"})
        if q.path in ("/", "/index.html") and q.method == "GET":
            t = (server.WEB / "index.html").read_text().replace("</head>", self.pc.tag(self.paired()) + "</head>").replace("</body>", BOOT + "</body>")
            return web.Response(text=t, content_type="text/html", headers={"Cache-Control": "no-cache"})
        if q.path in ("/yt", "/yt.js"):   # nur das Videobild für das Programm YouTube
            return web.FileResponse(HERE.parent / "web" / ("yt.js" if q.path == "/yt.js" else "yt.html"), headers={"Cache-Control": "no-cache"})
        if q.path in ("/brief", "/brief.js"):   # eine Unterhaltung für das Programm Mail
            return web.FileResponse(HERE.parent / "web" / ("brief.js" if q.path == "/brief.js" else "brief.html"), headers={"Cache-Control": "no-cache"})
        if q.path in ("/js/os.js", "/js/vms.js", "/js/nativ.js", "/os.css"):
            return web.FileResponse(HERE.parent / "web" / q.path.rsplit("/", 1)[-1], headers={"Cache-Control": "no-cache"})
        return await server.Start.guard(self, q, handler)

    def session(self, request):
        """Die eigenen Programme haben kein Cookie der Startseite, aber den Schlüssel dieses Geräts. Für sie gilt deren Anmeldung mit."""
        return request["mit"] if "mit" in request else super().session(request)

    async def mit(self, q, path):
        """Anfrage eines eigenen Programms an YouTube, Mail und Kalender. Ohne Server gibt es einen Benutzer nur auf diesem Laptop."""
        T = self.tube
        f = {"tube": T.save if q.method == "POST" else T.page, "tube/seen": T.seen, "tube/list": T.list, "tube/form": T.form, "tube/spots": T.spots, "tube/queue": T.queue, "tube/talk": T.talk, "google": T.info, "google/login": T.login, "kal": self.kal.tu if q.method == "POST" else self.kal.zeige}.get(path)
        if path == "mail" or path.startswith("mail/"):
            f = lambda q: self.post.gehe(q, path[5:])  # noqa: E731
        if path == "werk" or path.startswith("werk/"):
            f = lambda q: self.werk.gehe(q, path[5:])  # noqa: E731
        if not f:
            raise web.HTTPNotFound()
        s = next((s for i, s in reversed(list(self.sessions.live.items())) if i in self.sessions.all), None)
        if not s and self.sessions.all:
            return web.json_response({"error": "Die Startseite meldet sich gerade erst an. Gleich noch einmal versuchen", "gleich": True}, status=503)
        q["mit"] = s or self.allein
        if path == "tube" and q.method == "GET":
            return await self.seite(q, f)
        return await f(q)

    async def seite(self, q, f):
        """Seiten von YouTube: mit alt=1 sofort, was zuletzt da war. Das Zusammenstellen der Abos dauert sonst ein paar Sekunden."""
        k = {x: v for x, v in q.query.items() if x not in ("alt", "new")}
        o = HOME / "youtube-seiten"
        d = o / (hashlib.sha256(json.dumps([q["mit"].get("tube", "") or read(o / "wer.json", ""), sorted(k.items())]).encode()).hexdigest()[:32] + ".json")
        if q.query.get("alt"):
            return web.json_response(read(d, {"leer": True}), headers={"Cache-Control": "no-store"})
        r = await f(q)
        if k.get("p", "home") in ("home", "subs", "shorts", "liked", "lists", "list", "chan") and json.loads(r.body).get("key"):
            o.mkdir(exist_ok=True, mode=0o700)
            secret(o / "wer.json", json.dumps(q["mit"].get("tube", "")))
            secret(d, r.body.decode())
            for x in sorted(o.glob("*.json"), key=lambda x: -x.stat().st_mtime)[60:]:
                x.unlink(missing_ok=True)
        return r

    async def avatar(self, q):
        """Das Avatar-Programm desselben Benutzers nutzt die Anmeldung der Startseite mit. Es liest den Schlüssel selbst aus dessen
        Ordner. Ein Cookie reicht hier nicht, sonst käme auch eine in der Startseite eingebettete Seite an den Zugang."""
        if not hmac.compare_digest(q.headers.get("X-RAIDPool-Key", "").encode(), self.key.strip().encode()):
            raise web.HTTPForbidden(text="Nur für den Avatar")
        for i, s in reversed(list(self.sessions.live.items())):
            if i not in self.sessions.all:
                continue
            try:
                t = await self.token(s)
            except server.Gone:
                continue
            except (aiohttp.ClientError, asyncio.TimeoutError, OSError):
                raise web.HTTPServiceUnavailable(text="Home Assistant ist nicht erreichbar") from None
            return web.json_response({"ha": self.o["ha"], "access_token": t, "until": s["until"]}, headers={"Cache-Control": "no-store"})
        raise web.HTTPUnauthorized(text="Nicht angemeldet")

    def anmeldebild(self, data):
        """Dasselbe Bild auf dem Anmeldebildschirm, dann steht es vom Passwort bis zum Schreibtisch. Geprüft wird jedes Mal, denn hat es einmal nicht geklappt, bliebe dort sonst für immer ein altes."""
        neu = LOGIN / f"neu-{os.getuid()}.jpg"
        try:
            if (LOGIN / "hintergrund.jpg").read_bytes() == data:
                return
        except OSError:
            pass
        try:
            neu.write_bytes(data)
            neu.chmod(0o644)
            neu.replace(LOGIN / "hintergrund.jpg")
        except OSError as e:
            logging.warning("Bild für den Anmeldebildschirm: %s", e)

    async def os(self, q, path):
        job = asyncio.to_thread
        if path.startswith("mit/"):
            return await self.mit(q, path[4:])
        if path == "wall" and q.method == "POST":   # dasselbe Bild auch hinter der Startseite, für den Moment beim Anmelden
            data = await server.ganz(q.content, 12_000_000)
            if not data.startswith(b"\xff\xd8") or not data.rstrip(b"\0").endswith(b"\xff\xd9"):   # halbe Bilder zeigt GNOME mit leerer Fläche an
                raise ValueError("Kein vollständiges Bild")
            olds = list(HOME.glob("hintergrund-*.jpg"))
            self.anmeldebild(data)
            if len(olds) == 1 and olds[0].read_bytes() == data:   # dasselbe wie beim letzten Mal: nichts anfassen, sonst flackert es bei jedem Anmelden
                return web.json_response({"ok": True})
            f = HOME / f"hintergrund-{secrets.token_hex(3)}.jpg"
            f.write_bytes(data)
            for k in ("picture-uri", "picture-uri-dark"):
                await sh("gsettings", "set", "org.gnome.desktop.background", k, f.as_uri())
            await sh("gsettings", "set", "org.gnome.desktop.background", "picture-options", "zoom")
            for old in olds:   # erst jetzt, bis eben hat GNOME es noch gezeigt
                old.unlink(missing_ok=True)
            return web.json_response({"ok": True})
        if q.method == "GET":
            if path == "state":
                if built() != self.version:   # ein Update hat den Dienst ersetzt, systemd startet die neue Fassung
                    asyncio.get_running_loop().call_later(1, os.kill, os.getpid(), 15)
                return web.json_response({**await state(), "version": self.version, "updates": len(updates()["list"]), "paired": self.paired(), "loads": read(LOADS, [])})
            if path == "jd":   # JDownloader von deinem Server, siehe nebenan.py
                s = self.session(q)
                return web.json_response({"url": await self.jd.open(q.query.get("u", "")[:300], self.o["ha"], s["id"], lambda: self.token(s))})
            if path == "store":
                return web.json_response(await self.store.page(q.query.get("q", "")[:80], q.query.get("c", "")[:20]))
            if path == "store/wahl":
                return web.json_response(await self.store.wahl(q.query.get("id", "")[:120]))
            if path == "store/icon":
                f = self.store.icon(q.query.get("n", ""))
                if not f:
                    raise web.HTTPNotFound()
                return web.FileResponse(f, headers={"Cache-Control": "max-age=604800"})
            if path == "updates":
                return web.json_response(updates())
            if path == "quick":
                return web.json_response(await schnell.state())
            if path == "claude":
                return web.json_response(claude.state())
            if path == "hello":
                return web.json_response(await hello())
            if path == "orte":   # Alben und Personen aus dem Dateidienst (dateien.py)
                def orte():
                    d = json.loads((Path(os.environ.get("XDG_RUNTIME_DIR", "/run")) / "raidpool-dateien.json").read_text())
                    u = f"http://127.0.0.1:{int(d['port'])}/x/alben?" + urllib.parse.urlencode({"path": q.query.get("p", "")[:40], "vk": d["key"]})
                    with urllib.request.build_opener(urllib.request.ProxyHandler({})).open(u, timeout=15) as r:
                        return json.load(r)
                try:
                    return web.json_response(await job(orte))
                except (OSError, ValueError, KeyError):
                    return web.json_response({"items": []})
            if path == "wahl":   # eine einzelne Einstellung der Startseite für ein Programm
                return web.json_response({"v": (self.stand.get("s") or {}).get(q.query["k"]), "da": bool(self.stand.get("s"))})
            if path == "stand":   # was die Startseite zuletzt über ihre Einstellungen gesagt hat
                rev = self.stand.get("rev", 0)
                return web.json_response({"rev": rev} if str(rev) == q.query.get("seit") else self.stand)
            if path == "fotos":   # Bildersuche für den Hintergrund, auch ohne Anmeldung am Server
                text, fmt, page = re.sub(r'[":|~*]', " ", q.query.get("q", "")).strip()[:80], q.query.get("f", ""), min(int(q.query.get("p", "0") or 0), 40)
                fmt = fmt if fmt in server.PHOTO_FORMATS else ""
                return web.json_response({"l": await (self.wallhaven(text, fmt, page) if q.query.get("s") == "wallhaven" else self.photo_list(text or "landscape", fmt=fmt, page=page))})
            if path == "foto":
                d = server.DATA / "photos"
                f = d / (hashlib.sha256(q.query.get("u", "").encode()).hexdigest()[:32] + ".jpg")
                if not f.is_file():
                    raw = await self.fetch_photo(q.query.get("u", ""), 2 << 20)
                    d.mkdir(exist_ok=True)
                    f.write_bytes(raw)
                return web.FileResponse(f, headers={"Cache-Control": "max-age=604800", "Content-Type": "image/jpeg"})
            if path == "windows":
                return web.json_response(json.loads((await job(self.desk.shell, "List"))[0]))
            if path == "apps":
                return web.json_response(await job(self.desk.apps))
            if path == "seek":
                return web.json_response(await job(seek, q.query.get("q", "")[:80]))
            if path == "icon":
                f = self.desk.icon(q.query.get("id", ""))   # GTK gehört in den Hauptfaden
                if not f:
                    raise web.HTTPNotFound()
                return web.FileResponse(f, headers={"Cache-Control": "max-age=86400", "Content-Type": mimetypes.guess_type(f)[0] or "image/png", "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'"})
            if path == "report":
                return web.json_response({"text": await asyncio.to_thread(report)})
            if path == "screen":
                return web.json_response(await job(screen.show, gio))
            if path == "vms":
                return web.json_response({**await asyncio.to_thread(vms.overview), "job": read("/run/raidpool-add-vms.json", {"state": ""})["state"]})
            if path == "vms/one":
                return web.json_response(await asyncio.to_thread(vms.detail, q.query.get("id", "")))
            if path == "vms/isos":
                return web.json_response(await asyncio.to_thread(vms.isos))
            if path == "vms/pic":
                return web.Response(body=await asyncio.to_thread(vms.picture, q.query.get("id", "")), content_type="image/jpeg", headers={"Cache-Control": "no-store"})
            if path == "vm":
                return web.json_response(json.loads((await sh("raidpool-windows", "status"))[1] or '{"state":"none"}'))
        else:
            d = await q.json()
            if path == "stand":
                neu = {**self.stand, **{k: d[k] for k in d if k != "rev"}}
                if neu != self.stand:
                    self.stand = {**neu, "rev": self.stand.get("rev", 0) + 1}
            elif path == "launch":
                await job(self.desk.launch, str(d["id"]), str(d.get("arg") or ""))
            elif path == "web":   # nur für die Google-Anmeldung
                if not str(d["url"]).startswith("https://accounts.google.com/"):
                    raise ValueError("Diese Adresse öffnet sich hier nicht")
                await job(start, "google-chrome-stable" if Path("/usr/bin/google-chrome-stable").exists() else "xdg-open", *(["--new-window"] if Path("/usr/bin/google-chrome-stable").exists() else []), str(d["url"]))
            elif path == "window":
                m = {"activate": "Activate", "minimize": "Minimize", "close": "Close"}[d["do"]]
                await job(self.desk.shell, m, int(d["id"]))
            elif path == "play":
                await job(play, str(d["url"]), str(d.get("name") or "Video"), q.headers.get("Cookie", ""), list(d.get("list") or [])[:2000], d.get("at") or 0)
            elif path == "ready":   # die Startseite steht, der Schreibtisch darf eingeblendet werden
                await job(self.desk.shell, "Ready")
            elif path == "load":
                f = next((x["file"] for x in read(LOADS, []) if x["id"] == d["id"]), None)
                if not f:
                    raise ValueError("Diesen Download gibt es nicht mehr")
                if d["do"] == "stop":
                    LOADS.with_name(f"raidpool-stop-{int(d['id'])}").touch()
                else:
                    await job(start, "gio", "open", f if d["do"] == "open" else str(Path(f).parent))
            elif path == "home":
                await job(self.desk.shell, "Home")
            elif path == "volume":
                await sh("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{max(0, min(100, int(d['v'])))}%")
            elif path == "screen":
                await job(screen.change, gio, str(d["id"]), int(d["pct"]))
            elif path == "power":
                await sh(*POWER[d["do"]])
            elif path == "vms":
                if d.get("do") == "setup":
                    if (await sh("systemctl", "start", "--no-block", "raidpool-add@vms.service"))[0]:
                        raise ValueError("Das Einrichten ließ sich nicht starten")
                else:
                    return web.json_response(await asyncio.to_thread(vms.do, d))
            elif path == "vm":
                if d["do"] not in ("install", "start", "stop"):
                    raise ValueError("Unbekannter Befehl")
                await asyncio.create_subprocess_exec("systemd-run", "--user", "--collect", "-p", "KillMode=process", "raidpool-windows", d["do"])
            elif path == "store":
                if d.get("art") in ("apt", "snap"):
                    await self.store.paket(str(d["id"]), d["art"], str(d["name"]), bool(d["on"]))
                else:
                    await self.store.change(str(d["id"]), bool(d["on"]))
            elif path == "updates":
                unit = {"run": "raidpool-update.service", "check": "raidpool-check.service"}[d["do"]]
                if (await sh("systemctl", "start", "--no-block", unit))[0]:
                    raise ValueError("Updates darf nur ein Benutzer mit Verwaltungsrechten installieren")
            elif path == "back":
                if not re.fullmatch(ID, str(d["id"])) or (await sh("systemctl", "start", "--no-block", f"raidpool-back@{d['id']}.service"))[0]:
                    raise ValueError("Das darf nur ein Benutzer mit Verwaltungsrechten")
            elif path == "wear":
                await job(kleid.wear, {k: d.get(k) for k in ("acc", "dark", "round", "glas")})
            elif path == "quick":
                await schnell.change(d)
            elif path == "shot":
                await job(self.desk.shell, "Film" if d.get("film") else "Photo")
            elif path == "claude":
                if d["do"] == "look":
                    claude.look(bool(d["on"]))
                elif d["do"] != "install" or (await sh("systemctl", "start", "--no-block", "raidpool-add@claude.service"))[0]:
                    raise ValueError("Programme darf nur ein Benutzer mit Verwaltungsrechten installieren")
            elif path == "hello":
                if d["do"] == "driver":
                    if (await sh("systemctl", "start", "--no-block", "raidpool-add@finger.service"))[0]:
                        raise ValueError("Treiber darf nur ein Benutzer mit Verwaltungsrechten installieren")
                elif d["do"] == "finger":
                    await asyncio.to_thread(start, "gnome-control-center", "system", "users")
                else:   # fragt vorher nach dem Passwort, damit niemand am offenen Laptop sein eigenes Gesicht anlernt
                    unit = {"learn": "raidpool-face", "forget": "raidpool-faceoff"}[d["do"]]
                    if (await sh("systemctl", "start", "--no-block", f"{unit}@{getpass.getuser()}.service", timeout=180))[0]:
                        raise ValueError("Ohne dein Passwort geht das nicht")
            elif path == "login":
                self.asked = bool(d["on"])
            elif path == "pair":
                await job(self.pair, d)
            elif path == "link":   # später mit einem Server verbinden; der Dienst startet mit der neuen Adresse neu
                u = server.urlsplit(str(d["url"]).strip())
                if u.scheme not in ("http", "https") or not u.hostname or u.username:
                    raise ValueError("Bitte eine Adresse wie https://ha.example.com eingeben")
                secret(HOME / "own.json", json.dumps({"ha": f"{u.scheme}://{u.netloc}"}))
                asyncio.get_running_loop().call_later(1, os.kill, os.getpid(), 15)
            elif path == "settings":
                p = d.get("p")
                await asyncio.to_thread(start, "gnome-control-center", *(["system", p] if p in ("users", "datetime", "region") else [p] if p in ("wifi", "power", "sound", "display", "bluetooth", "keyboard", "printers", "mouse", "network", "privacy") else []))
            else:
                raise web.HTTPNotFound()
            return web.json_response({"ok": True})
        raise web.HTTPNotFound()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    async def main():
        o = OsStart()

        async def side():   # Zugabe: Klappt sie nicht, läuft die Startseite trotzdem
            await asyncio.sleep(1)
            try:
                await o.jd.start()
            except Exception as e:
                logging.warning("JDownloader im Fenster: %s", e)
        extra = asyncio.create_task(side())
        kal = asyncio.create_task(o.kal.immer())  # noqa: F841
        post = asyncio.create_task(o.post.immer())  # noqa: F841
        try:
            await o.run()
        finally:
            extra.cancel()

    asyncio.run(main())
