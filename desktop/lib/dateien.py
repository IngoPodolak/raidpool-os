#!/usr/bin/env python3
"""Dateidienst: Dateien dieses Laptops und des Servers hinter einer Schnittstelle, dazu Papierkorb, Aufträge und der Abgleich der Offline-Ordner.
Läuft unabhängig von der Startseite und auch ganz ohne Server. Zugang nur für Programme dieses Benutzers: Port und Schlüssel stehen in einer
Datei, die nur er lesen kann. Die Grundlage kommt aus dem Paket raidpool-linux."""
import json
import os
import shutil
import subprocess
import sys
import tarfile
import threading
import time
import urllib.parse
import zipfile
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, os.environ.get("RPOS_CLIENT", "/usr/lib/raidpool"))
from raidpool_linux import conn, desktop, httpd, jobs, localfs, offline  # noqa: E402
from raidpool_linux.conn import load_json, save_json  # noqa: E402
from raidpool_linux.host import OPEN_DIR, Host, path_to_target  # noqa: E402

sys.path.insert(0, str(Path(__file__).resolve().parent))
import betrachter  # noqa: E402

# Öffnen mit dem gewählten Programm statt immer mit dem Standard
desktop.open_with_system = lambda f: betrachter.starten(f, betrachter.MIT.pop(f, ""))

RUN = Path(os.environ.get("XDG_RUNTIME_DIR") or conn.CACHE_DIR) / "raidpool-dateien.json"
MINE = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "raidpool-os", "dateien.json")
DONE = ("fertig", "abgebrochen", "fehler")


class Ui:
    """Was Öffnen und Abgleich melden wollen."""
    def __init__(self):
        self.notes = []

    def open_files(self, root=None, path=None, select=None):
        subprocess.Popen(["raidpool-dateien", *([f"rp:{root}/{select or path or ''}"] if root else [])], start_new_session=True)

    def open_window(self, _path):
        subprocess.Popen(["raidpool", "--admin"], start_new_session=True)

    def window_cmd(self, _a): pass  # noqa: E704
    def run_js(self, _c): pass  # noqa: E704
    def reload_all(self): STATE.bump(files=True)  # noqa: E704

    def toast(self, t):
        self.notes.append([time.time(), str(t)[:300]])
        self.notes = self.notes[-20:]
        STATE.bump()


class State:
    """Zählt jede Änderung. Die Fenster warten darauf, statt ständig nachzufragen."""
    def __init__(self):
        self.c = threading.Condition()
        self.rev = self.files = 1

    def bump(self, files=False):
        with self.c:
            self.rev += 1
            self.files += bool(files)
            self.c.notify_all()

    def wait(self, since, sec):
        with self.c:
            self.c.wait_for(lambda: self.rev != since, sec)
            return self.rev


STATE = State()
NEU = threading.Event()


def old_app():
    """Läuft das frühere Programm, macht es den Abgleich. Zwei zugleich kämen sich in die Quere."""
    return subprocess.run(["pgrep", "-u", str(os.getuid()), "-f", "raidpool_linux[./]?(gui|__main__)?$|/usr/bin/raidpool( |$)"], capture_output=True, check=False).returncode == 0


class Sync(offline.Offline):
    def sync(self, pull=True):
        if not old_app():
            super().sync(pull)


def real(server, off, root, path):
    """Echter Pfad auf diesem Gerät, falls es einen gibt."""
    if localfs.is_local(root):
        return localfs.resolve(root, path)[1]
    f = off.local_of(root, path)
    return f if off.state_of(root, path) and os.path.exists(f) else ""


def taken(server, dest, names):
    """Welche Namen gibt es im Ziel auf dem Server schon?"""
    j = server.json("GET", "/api/fm/list?" + urllib.parse.urlencode({"root": dest.get("root"), "path": dest.get("path") or "", "hidden": 1}))
    have = {x["name"] for x in j.get("items") or []}
    return [n for n in names if n in have]


def base(i):
    return i["path"].rstrip("/").rsplit("/", 1)[-1]


def pack(root, path, names, name):
    """Ausgewähltes in eine Zip-Datei packen."""
    d = localfs.resolve(root, path)[1]
    out = localfs.unique(os.path.join(d, localfs.clean(name)))
    src = [os.path.join(d, localfs.clean(n)) for n in names]
    job = jobs.Job("zip", os.path.basename(out), dest=os.path.basename(d))

    def run(j):
        files = [f for s in src for f in localfs._walk_local(s)]
        j.total, j.total_files = sum(os.path.getsize(f) for f in files), len(files)
        tmp = out + ".rp-part"
        try:
            with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED, compresslevel=5) as z:
                for s in src:
                    if os.path.isdir(s) and not os.listdir(s):
                        z.write(s, os.path.basename(s) + "/")
                for f in files:
                    with open(f, "rb") as a, z.open(zipfile.ZipInfo.from_file(f, os.path.relpath(f, d)), "w", force_zip64=True) as b:
                        while chunk := a.read(1 << 20):
                            b.write(chunk)
                            j.add(len(chunk))
                    j.file_done()
            os.replace(tmp, out)
        finally:
            if os.path.exists(tmp):
                os.remove(tmp)
        STATE.bump(files=True)
    job.run(run)
    return {"ok": True, "local": job.id, "name": os.path.basename(out)}


def unpack(root, path):
    """Archiv in einen neuen Ordner daneben entpacken. Einträge, die nach außen zeigen, werden nicht angenommen."""
    f = localfs.resolve(root, path)[1]
    stem = os.path.basename(f)
    for e in (".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".zip", ".tar", ".7z", ".rar"):
        if stem.lower().endswith(e):
            stem = stem[:-len(e)]
            break
    out = localfs.unique(os.path.join(os.path.dirname(f), stem or "Archiv"))
    job = jobs.Job("extract", os.path.basename(f), dest=os.path.basename(out))

    def run(j):
        os.mkdir(out)
        try:
            if zipfile.is_zipfile(f):
                with zipfile.ZipFile(f) as z:
                    l = z.infolist()
                    j.total, j.total_files = sum(x.file_size for x in l), len(l)
                    for x in l:
                        z.extract(x, out)
                        j.add(x.file_size)
                        j.file_done()
            elif tarfile.is_tarfile(f):
                with tarfile.open(f) as t:
                    t.extractall(out, filter="data")
            else:
                tool = shutil.which("7z") or shutil.which("7za") or shutil.which("bsdtar")
                if not tool:
                    raise ValueError("Für dieses Format fehlt das Programm 7-Zip")
                c = [tool, "-xf", f, "-C", out] if tool.endswith("bsdtar") else [tool, "x", "-y", "-p-", "-o" + out, "--", f]
                if subprocess.run(c, capture_output=True, stdin=subprocess.DEVNULL, check=False).returncode:
                    raise ValueError("Das Archiv ist beschädigt oder mit einem Passwort geschützt")
        except Exception:
            shutil.rmtree(out, ignore_errors=True)
            raise
        finally:
            STATE.bump(files=True)
    job.run(run)
    return {"ok": True, "local": job.id, "name": os.path.basename(out)}


class Handler(httpd.Handler):
    def _route(self, method):
        u = urllib.parse.urlsplit(self.path)
        if not u.path.startswith("/x/"):
            return super()._route(method)
        if not self._ok():
            return None
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        try:
            b = json.loads(self._body() or b"{}") if method == "POST" else {}
            return self._json(200, self.extra(method, u.path[3:], q, b))
        except (BrokenPipeError, ConnectionResetError):
            return None
        except ConnectionError:
            return self._json(503, {"error": "Keine Verbindung zum Server"})
        except (ValueError, OSError, KeyError, zipfile.BadZipFile) as e:
            return self._json(400, {"error": str(e.strerror if isinstance(e, OSError) and e.strerror else e)})

    def extra(self, method, p, q, b):
        A, S = self.A, self.A.server
        if p == "warten":   # liefert, sobald sich etwas geändert hat, spätestens nach 25 Sekunden
            busy = any(j["state"] not in DONE for j in A.all_jobs())
            rev = STATE.wait(int(q.get("seit") or 0), 1 if busy else 25)
            A.fresh()
            return {"rev": rev, "dateien": STATE.files, "online": bool(S.resolve()), "gekoppelt": A.s.paired, "server": A.s.get("server") or "Server", "jobs": A.all_jobs(), "meldungen": [m for m in A.ui.notes if time.time() - m[0] < 30]}
        if p == "orte":
            return {**self._roots(), "favoriten": load_json(MINE, {}).get("favoriten", [])}
        if p == "merken" and method == "POST":
            d = load_json(MINE, {})
            d.update({k: b[k] for k in ("favoriten", "ansicht") if k in b})
            save_json(MINE, d)
            STATE.bump()
            return {"ok": True}
        if p == "gemerkt":
            return load_json(MINE, {})
        if p == "programme":
            return {"programme": betrachter.programme(q["name"])}
        if p == "seiten":   # Dokument als Seiten, als Datei auf diesem Gerät
            return {"pfad": betrachter.seiten(betrachter.hier(S, A.off, real, q["root"], q["path"], q.get("zeit", "")))}
        if p == "echt":
            return {"pfad": real(S, A.off, q["root"], q.get("path", ""))}
        if p == "wo":
            t = path_to_target(q["pfad"])
            if not t:
                raise ValueError("Diesen Ort gibt es nicht")
            return {"root": t[0], "path": t[1], "wahl": (t[2] or "").rsplit("/", 1)[-1]}
        if p == "offline" and method == "POST":
            A.fresh(force=True)
            A.host.handle({"cmd": "offline", "root": b["root"], "paths": b["paths"], "on": bool(b.get("an")), "pinned": True})
            STATE.bump(files=True)
            return {"ok": True}
        if p == "oeffnen" and method == "POST":
            if b.get("app"):
                root, path = b["root"], b["path"].strip("/")
                for f in (real(S, A.off, root, path), os.path.join(OPEN_DIR, A.off.folder(root), *path.split("/"))):
                    betrachter.MIT[f] = b["app"]
            A.host.open(b, False)
            return {"ok": True}
        if p == "abbrechen" and method == "POST":
            if str(b["id"]).startswith("L"):
                jobs.cancel(b["id"])
                return {"ok": True}
            return S.json("POST", "/api/fm/cancel", {"id": b["id"]})
        if p == "aufraeumen" and method == "POST":
            jobs.clear_done()
            if S.resolve():
                S.json("POST", "/api/fm/clear_done", {})
            STATE.bump()
            return {"ok": True}
        if p == "uebertragen" and method == "POST":
            return self.move(b)
        if p == "papierkorb":
            own = [{**x, "wo": "laptop"} for x in localfs.trash_list()["items"]]
            far = [{**x, "wo": "server"} for x in S.json("GET", "/api/fm/trash").get("items") or []] if S.resolve() else []
            return {"items": sorted(own + far, key=lambda x: -(x.get("t") or 0))}
        if p in ("zurueckholen", "endgueltig", "leeren") and method == "POST":
            ids = {w: [x["id"] for x in b.get("items") or [] if x["wo"] == w] for w in ("laptop", "server")}
            if p == "zurueckholen":
                if ids["laptop"]:
                    localfs.trash_restore(ids["laptop"])
                if ids["server"]:
                    S.json("POST", "/api/fm/trash/restore", {"ids": ids["server"]})
            else:
                every = p == "leeren"
                if every or ids["laptop"]:
                    localfs.trash_purge(ids["laptop"], everything=every)
                if (every and S.resolve()) or ids["server"]:
                    S.json("POST", "/api/fm/trash/purge", {"all": True} if every else {"ids": ids["server"]})
            STATE.bump(files=True)
            return {"ok": True}
        if p == "rueckgaengig" and method == "POST":   # zuletzt Gelöschtes dieses Laptops zurück an seinen Platz
            want = {localfs.resolve(b["root"], x, False)[1] for x in b["paths"]}
            ids = {}
            for x in localfs.trash_list()["items"]:   # neueste zuerst
                if x["orig"] in want:
                    ids.setdefault(x["orig"], x["id"])
            localfs.trash_restore(list(ids.values()))
            STATE.bump(files=True)
            return {"ok": True}
        if p in ("packen", "entpacken") and method == "POST":
            if localfs.is_local(b["root"]):
                return pack(b["root"], b.get("path", ""), b["names"], b["name"]) if p == "packen" else unpack(b["root"], b["path"])
            return S.json("POST", "/api/fm/compress" if p == "packen" else "/api/fm/extract", b, timeout=600)
        raise ValueError("Das kennt der Dateidienst nicht")

    def move(self, b):
        """Kopieren und Verschieben. Wer Dateien aus einem anderen Programm bringt, nennt ihren echten Pfad („datei“)."""
        A, items = self.A, []
        for i in b.get("items") or []:
            if "datei" in i:
                f = os.path.normpath(i["datei"])
                t = localfs.root_of_path(os.path.dirname(f))
                if not t or not os.path.lexists(f):
                    raise ValueError("Diese Datei gibt es nicht mehr")
                i = {"root": t[0], "path": f"{t[1]}/{os.path.basename(f)}".strip("/")}
            items.append({"root": i["root"], "path": i["path"].strip("/")})
        dest = b["dest"]
        dest = {"root": dest["root"], "path": (dest.get("path") or "").strip("/")}
        if b["op"] == "move":
            items = [i for i in items if not (i["root"] == dest["root"] and i["path"].rpartition("/")[0] == dest["path"])]   # liegt schon dort
            if not items:
                return {"ok": True}
        conflict = b.get("conflict") or "ask"
        # Im selben Ordner kopiert: eine zweite Fassung anlegen statt zu fragen
        if b["op"] == "copy" and all(i["root"] == dest["root"] and i["path"].rpartition("/")[0] == dest["path"] for i in items):
            conflict = "rename"
        here = any(localfs.is_local(i["root"]) for i in items)
        if here and not localfs.is_local(dest["root"]) and conflict in ("ask", "skip"):
            clash = taken(A.server, dest, [base(i) for i in items])
            if clash and conflict == "ask":
                return {"conflicts": clash}
            items = [i for i in items if base(i) not in clash]
            if not items:
                return {"ok": True}
            conflict = "rename"
        d = {"op": b["op"], "items": items, "dest": dest, "conflict": conflict}
        if here or localfs.is_local(dest["root"]):
            r = localfs.transfer(A.server, d)
        else:
            r = A.server.json("POST", "/api/fm/transfer", d)
        NEU.set()
        STATE.bump()
        return r


class App(httpd.App):
    def start(self, port=0):
        me = self

        class H(Handler):
            A = me
        srv = ThreadingHTTPServer(("127.0.0.1", port), H)
        srv.daemon_threads = True
        self.port = srv.server_address[1]
        self.ui, self.seen, self.far, self.was = Ui(), {}, [], {}
        self.host = Host(self, self.ui)
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        return self

    def fresh(self, force=False):
        """Kopplung und Offline-Liste können auch andere Programme ändern (Startseite, früherer Dateimanager)."""
        for f, o, k, d in ((conn.SETTINGS, self.s, "data", {}), (offline.LIST, self.off, "items", []), (offline.STATE, self.off, "bases", {})):
            try:
                at = os.stat(f).st_mtime_ns
            except OSError:
                continue
            if self.seen.get(f) != at and (force or not self.off.busy):
                self.seen[f] = at
                setattr(o, k, load_json(f, d))
                if f == conn.SETTINGS:
                    self.server.failed()

    def all_jobs(self):
        return [{**j, "wo": "laptop"} for j in jobs.snapshot()] + self.far

    def watch(self):
        """Aufträge des Servers holen und fertige melden, damit die Ordner sich auffrischen."""
        while True:
            try:
                far = [{"id": j["id"], "kind": j.get("op") or j.get("kind") or "copy", "name": j.get("name") or (j.get("names") or ["Auftrag"])[0], "dest": j.get("dest_name") or "Server", "bytes": j.get("bytes") or 0,
                        "total": j.get("total") or 0, "files": j.get("files") or 0, "total_files": j.get("total_files") or 0, "state": j.get("state"), "error": j.get("error"), "speed": j.get("speed") or 0, "wo": "server"}
                       for j in self.server.json("GET", "/api/fm/jobs", timeout=8).get("jobs") or []] if self.server.resolve() else []
            except (ValueError, ConnectionError, KeyError, TypeError, AttributeError):
                far = []
            changed, self.far = far != self.far, far
            now = {j["id"]: j["state"] for j in self.all_jobs()}
            done = [i for i, s in now.items() if s in DONE and self.was.get(i) != s]
            self.was = now
            if changed or done:
                STATE.bump(files=bool(done))
            busy = any(s not in DONE for s in now.values())
            NEU.wait(.7 if busy else 5)   # ein neuer Auftrag weckt sofort
            if NEU.is_set():
                NEU.clear()
                time.sleep(.3)


def show_items(app):
    """„Im Ordner zeigen“ aus anderen Programmen, zum Beispiel nach einem Download in Chrome."""
    try:
        from gi.repository import Gio, GLib
    except ImportError:
        return
    xml = '<node><interface name="org.freedesktop.FileManager1">' + "".join(f'<method name="{m}"><arg type="as" direction="in"/><arg type="s" direction="in"/></method>' for m in ("ShowFolders", "ShowItems", "ShowItemProperties")) + "</interface></node>"

    def call(_c, _s, _p, _i, _m, args, inv):
        for uri in args.unpack()[0][:5]:
            subprocess.Popen(["raidpool-dateien", uri], start_new_session=True)
        inv.return_value(None)

    def ready(con, _n):
        con.register_object("/org/freedesktop/FileManager1", Gio.DBusNodeInfo.new_for_xml(xml).interfaces[0], call, None, None)
    Gio.bus_own_name(Gio.BusType.SESSION, "org.freedesktop.FileManager1", Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT | Gio.BusNameOwnerFlags.REPLACE, ready, None, None)
    GLib.MainLoop().run()


def main():
    s = conn.Settings()
    srv = conn.Server(s)
    off = Sync(srv)
    app = App(s, srv, off).start()
    off.on_change = lambda: STATE.bump(files=True)
    srv.on_change.append(lambda _on: STATE.bump(files=True))
    jobs.listeners.append(lambda _l: STATE.bump())
    if desktop.autostart_enabled():   # den Abgleich macht jetzt dieser Dienst
        desktop.set_autostart(False)
    threading.Thread(target=app.watch, daemon=True).start()
    threading.Thread(target=show_items, args=(app,), daemon=True).start()
    fd = os.open(RUN, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({"port": app.port, "key": app.key, "pid": os.getpid()}, f)
    threading.Event().wait()


if __name__ == "__main__":
    main()
