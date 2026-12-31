"""Dateien dieses Geräts in der Startseite: derselbe Dateimanager wie im Programm „RAIDPool“, erreichbar unter /pc/.
Er kennt die Ordner des Geräts, was offline verfügbar ist, und mit Verbindung auch die Ordner des Servers."""
import asyncio
import json
import os
import re
import subprocess
import sys

import aiohttp
from aiohttp import web

import film
from start import start

SHIM = """<script>window.rpLinux={version:%s};window.chrome=window.chrome||{};window.chrome.webview={postMessage:(m)=>{if(m&&m.cmd==="download"){const a=document.createElement("a");a.href=m.url;a.download=m.name||"";document.body.append(a);a.click();a.remove();return}fetch("/pc/host",{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(m)}).catch(()=>{});},addEventListener(){},removeEventListener(){}};</script>"""
KEEP = ("Content-Type", "Content-Length", "Content-Range", "Accept-Ranges", "Content-Disposition", "Cache-Control", "ETag", "Last-Modified")
FILM = {"/pc/api/fm/" + x for x in ("probe", "stream", "subs", "vframe")}


class Ui:
    """Was der Dateimanager vom Programm erwartet. Eigene Fenster öffnet hier das Programm „RAIDPool“."""

    def open_files(self, root=None, path=None, select=None):
        from raidpool_linux import localfs
        try:
            full = [localfs.resolve(root, select or path or "")[1]] if root and localfs.is_local(root) else []
        except (OSError, ValueError):
            full = []
        start("raidpool", *full)

    def open_window(self, path):
        start("raidpool", "--admin")

    def window_cmd(self, _a):
        pass

    def run_js(self, _code):
        pass

    def reload_all(self):
        pass

    def toast(self, text):
        start("notify-send", "RAIDPool", str(text)[:300])


class Pc:
    def __init__(self):
        self.app = self.host = self.http = None
        self.movie = film.Transcoder()
        try:
            sys.path.insert(0, os.environ.get("RPOS_CLIENT", "/usr/lib/raidpool"))
            from raidpool_linux.conn import Server, Settings
            from raidpool_linux.host import Host
            from raidpool_linux.httpd import App
            from raidpool_linux.offline import Offline

            class Quiet(Offline):   # den Abgleich macht das Programm „RAIDPool“, hier wird nur gelesen, was da ist
                def _loop(self):
                    pass
            s = Settings()
            srv = Server(s)
            self.app = App(s, srv, Quiet(srv)).start()
            self.host = Host(self.app, Ui())
            self.app.host = self.host.handle
        except (ImportError, OSError, SystemExit):   # Dateimanager fehlt: die Startseite läuft ohne diesen Teil
            self.app = None
        self.seen = {}

    def fresh(self):
        """Kopplung und Offline-Liste ändert das Programm „RAIDPool“. Neues hier übernehmen."""
        from raidpool_linux import conn, offline
        for f, o, k, d in ((conn.SETTINGS, self.app.s, "data", {}), (offline.LIST, self.app.off, "items", []), (offline.STATE, self.app.off, "bases", {})):
            try:
                at = os.stat(f).st_mtime_ns
            except OSError:
                continue
            if self.seen.get(f) != at:
                self.seen[f] = at
                setattr(o, k, conn.load_json(f, d))

    @property
    def ready(self):
        return self.app is not None

    def tag(self, paired):
        d = {"base": "/pc/", "name": "Dieser Laptop", "app": "os", "all": bool(paired)}
        return f"<script>window.rpDevice={json.dumps(d)}</script>" if self.ready else ""

    async def film(self, q, what):
        """Abspielplan, umgewandelter Strom, Untertitel und Standbild für Videos auf diesem Gerät."""
        from raidpool_linux import localfs
        g, num = q.query, lambda k, t, d=None: t(q.query[k]) if re.fullmatch(r"\d{1,7}(\.\d+)?", q.query.get(k, "")) else d
        caps = [c for c in g.get("caps", "").split(",") if c]
        try:
            full = localfs.resolve(g["root"], g.get("path", ""))[1]
            if what == "probe":
                return web.json_response(await asyncio.to_thread(self.movie.probe, full, caps, num("a", int)))
            if what == "subs":
                return web.Response(body=await asyncio.to_thread(self.movie.subtitle, full, num("i", int, 0)), headers={"Content-Type": "text/vtt; charset=utf-8"})
            if what == "vframe":
                return web.Response(body=await asyncio.to_thread(self.movie.frame, full, num("t", float, 0)), headers={"Content-Type": "image/jpeg", "Cache-Control": "private, max-age=86400"})
            proc, b = await asyncio.to_thread(self.movie.open, full, num("t", float, 0), caps, num("a", int))
        except (ValueError, OSError, subprocess.SubprocessError) as e:
            return web.json_response({"error": str(e)}, status=400)
        out = web.StreamResponse(headers={"Content-Type": "video/mp4", "Cache-Control": "no-store"})
        try:
            await out.prepare(q)
            while b:
                await out.write(b)
                b = await asyncio.to_thread(proc.stdout.read1, 1 << 16)
            await out.write_eof()
        except (ConnectionError, aiohttp.ClientError):
            pass   # weggeklickt oder gespult
        finally:
            proc.kill()
            await asyncio.to_thread(proc.wait)
        return out

    async def answer(self, q):
        if not self.ready:
            raise web.HTTPNotFound()
        path = q.raw_path[len("/pc/"):]
        self.fresh()
        if q.path == "/pc/host":
            m = await q.json()
            if m.get("cmd") == "offline":   # die Liste führt das Programm, zwei Schreiber kämen sich in die Quere
                self.host.ui.toast("Offline verfügbar machen geht im Programm „RAIDPool“, es öffnet sich jetzt")
                self.host.ui.open_files()
            elif m.get("cmd") != "win":
                await asyncio.to_thread(self.host.handle, m)
            return web.json_response({"ok": True})
        if q.path in FILM and q.query.get("root", "").startswith("local:"):
            return await self.film(q, q.path[11:])
        self.http = self.http or aiohttp.ClientSession(auto_decompress=False, timeout=aiohttp.ClientTimeout(total=None, sock_connect=5), cookie_jar=aiohttp.DummyCookieJar())
        head = {k: q.headers[k] for k in ("Content-Type", "Content-Length", "Range", "If-None-Match", "If-Modified-Since", "Accept") if k in q.headers}
        head["Cookie"] = "rpk=" + self.app.key
        async with self.http.request(q.method, f"http://127.0.0.1:{self.app.port}/web/{path}", headers=head, data=q.content if q.can_read_body else None, allow_redirects=False) as r:
            if q.path == "/pc/index.html" and r.status == 200:
                from raidpool_linux import VERSION
                t = (await r.text()).replace("<head>", "<head>" + SHIM % json.dumps(VERSION), 1)
                return web.Response(text=t, content_type="text/html", headers={"Cache-Control": "no-cache"})
            out = web.StreamResponse(status=r.status, headers={k: r.headers[k] for k in KEEP if k in r.headers})
            await out.prepare(q)
            try:
                async for b in r.content.iter_chunked(1 << 16):
                    await out.write(b)
                await out.write_eof()
            except (ConnectionError, aiohttp.ClientError):
                pass   # Video weggeklickt
            return out
