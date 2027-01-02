"""Kleiner RAIDPool-Server zum Testen: dieselben Anfragen wie der echte, Dateien in einem eigenen Ordner. Aufruf: fake_server.py <Ordner> <Port>"""
import json
import os
import sys
import tempfile
import threading
import time
import urllib.parse
from http.server import ThreadingHTTPServer

D, PORT = os.path.realpath(sys.argv[1]), int(sys.argv[2])
os.environ["HOME"] = tempfile.mkdtemp()
os.environ["XDG_DATA_HOME"] = os.environ["HOME"] + "/daten"
os.environ["XDG_CACHE_HOME"] = os.environ["HOME"] + "/cache"
sys.path.insert(0, os.environ["RPOS_CLIENT"])
sys.path.insert(1, os.path.dirname(os.path.abspath(__file__)))
import fake_medien
import fake_papier  # noqa: E402
from raidpool_linux import httpd, jobs, localfs  # noqa: E402

localfs.roots = lambda: [{"id": "local:p1", "name": "Pool", "icon": "pool", "path": D, "kind": "local"}]
localfs.subprocess.run = lambda *a, _r=localfs.subprocess.run, **k: type("R", (), {"returncode": 1})() if a[0][:2] == ["gio", "trash"] else _r(*a, **k)
up = lambda r: "local:" + r.split(":", 1)[1] if r and r.startswith("pool:") else r  # noqa: E731


LINKS = []


class H(httpd.Handler):
    A = type("A", (), {"key": "x"})()

    def _json(self, code, obj):
        if isinstance(obj, dict) and str(obj.get("root", "")).startswith("local:"):
            obj = {**obj, "root": "pool:" + obj["root"][6:]}
        super()._json(code, obj)

    def _route(self, method):
        u = urllib.parse.urlsplit(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        if u.path == "/app/ping":
            return self._json(200, {"app": "RAIDPool", "server": "Testserver"})
        if self.headers.get("X-RAIDPool-Device") != "geheim":
            return self._json(401, {"error": "Kein Zugang"})
        sub = u.path[len("/api/fm/"):]
        q["root"] = up(q.get("root"))
        if sub == "upload" and os.environ.get("LANGSAM"):   # wie über WLAN
            time.sleep(.25)
        try:
            b = json.loads(self._body() or b"{}") if method == "POST" else {}
            if fake_papier.antwort(self, method, u.path, sub, q, b, D):
                return None
            if fake_medien.antwort(self, method, u, q, b, D):
                return None
            if "root" in b:
                b["root"] = up(b["root"])
            if sub == "roots":
                return self._json(200, {"roots": [{"id": "pool:p1", "name": "Pool", "kind": "pool", "mounted": True, "free": 4 * 10**12, "total": 10**13, "writable": True}, {"id": "immich", "name": "Immich", "kind": "immich", "mounted": True, "writable": False}]})
            if sub == "jobs":
                return self._json(200, {"jobs": [j for j in jobs.snapshot()]})
            if sub == "trash":
                return self._json(200, localfs.trash_list())
            if sub == "trash/restore":
                return self._json(200, {"restored": localfs.trash_restore(b["ids"])})
            if sub == "trash/purge":
                return self._json(200, {"n": localfs.trash_purge(b.get("ids"), bool(b.get("all")))})
            if sub == "transfer":
                return self._json(200, localfs.transfer(None, {**b, "items": [{**i, "root": up(i["root"])} for i in b["items"]], "dest": {**b["dest"], "root": up(b["dest"]["root"])}}))
            if u.path == "/api/links":
                return self._json(200, {"links": LINKS, "cfg": {"default_days": 30}})
            if u.path == "/api/links/create":
                LINKS.append({**b, "id": f"l{len(LINKS)}", "url": f"https://nas.example.com/s/abc{len(LINKS)}"})
                return self._json(200, LINKS[-1])
            if u.path == "/api/links/delete":
                LINKS[:] = [x for x in LINKS if x["id"] != b["id"]]
                return self._json(200, {"ok": True})
            if sub == "undo":
                return self._json(200, {"ok": True, "done": 1, "failed": []})
            if sub in ("cancel", "clear_done", "pause"):
                return self._json(200, {"ok": True})
            return self._local(method, sub, q, b, q["root"] or b.get("root"))
        except (ValueError, OSError) as e:
            return self._json(400, {"error": str(e)})


if __name__ == "__main__":
    if os.environ.get("FOTOS"):
        fake_medien.dateien(D)
    s = ThreadingHTTPServer(("127.0.0.1", PORT), H)
    s.daemon_threads = True
    threading.Thread(target=s.serve_forever).start()
