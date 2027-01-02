#!/usr/bin/env python3
"""Dateidienst: Dateien dieses Laptops und des Servers hinter einer Schnittstelle, dazu Papierkorb, Aufträge und der Abgleich der Offline-Ordner.
Läuft unabhängig von der Startseite und auch ganz ohne Server. Zugang nur für Programme dieses Benutzers: Port und Schlüssel stehen in einer
Datei, die nur er lesen kann. Die Grundlage kommt aus dem Paket raidpool-linux."""
import http.client
import json
import os
import shutil
import subprocess
import sys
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
import archiv  # noqa: E402
import betrachter  # noqa: E402
import medien  # noqa: E402
import papiere  # noqa: E402
import merkmale  # noqa: E402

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


def fuer_dialog(server, app, x, art):
    """Ein Pfad auf diesem Gerät für ein anderes Programm. Dateien vom Server werden geholt, gespeicherte gehen zurück dorthin."""
    root, path = x["root"], x["path"].strip("/")
    if localfs.is_local(root):
        return localfs.resolve(root, path, must_exist=art != "speichern")[1]
    if f := real(server, app.off, root, path):
        return f
    f = app.off.local_of(root, path)
    if art == "speichern" and app.off.state_of(root, os.path.dirname(path)) and os.path.isdir(os.path.dirname(f)):
        return f   # der Ordner ist ohnehin auf dem Laptop, den Rest macht der Abgleich
    if art == "ordner":
        raise ValueError("Dieser Ordner liegt nur auf dem Server. Mach ihn zuerst offline verfügbar, dann kann ihn jedes Programm benutzen")
    f = os.path.join(OPEN_DIR, app.off.folder(root), *path.split("/"))
    os.makedirs(os.path.dirname(f), exist_ok=True)
    if art == "speichern":
        threading.Thread(target=app.host.neu, args=(root, path, f, os.path.getmtime(f) if os.path.exists(f) else 0), daemon=True).start()
        return f
    job, ok = jobs.Job("open", x.get("name") or os.path.basename(path), dest="Öffnen"), threading.Event()

    def run(j):
        try:
            j.total, j.total_files = int(x.get("size") or 0), 1
            app.server.download(root, path, f, j.add)
            j.file_done()
            ok.datei = True
            threading.Thread(target=app.host._watch, args=(root, path, f), daemon=True).start()
        finally:
            ok.set()
    job.run(run)
    ok.wait()
    if not getattr(ok, "datei", False):
        raise ValueError(f"„{os.path.basename(path)}“ ließ sich nicht laden")
    return f


class Wirt(Host):
    def neu(self, root, path, dest, alt):
        """Ein Programm speichert auf den Server: warten, bis die Datei geschrieben ist, hochladen und danach weiter beobachten."""
        end, last = time.time() + 3600, None
        while time.time() < end:
            time.sleep(1)
            try:
                jetzt = (os.path.getmtime(dest), os.path.getsize(dest))
            except OSError:
                continue
            if jetzt[0] <= alt or jetzt != last:   # noch alt oder noch im Schreiben
                last = jetzt
                continue
            parent, name = path.rsplit("/", 1) if "/" in path else ("", path)
            try:
                self.A.server.upload(dest, root, parent, name, overwrite=True)
                self.ui.toast(f"„{name}“ auf dem Server gespeichert")
                STATE.bump(files=True)
            except Exception as err:  # noqa: BLE001
                self.ui.toast(f"„{name}“ konnte nicht gespeichert werden: {err}")
            return self._watch(root, path, dest)


def blick(root, path, n=3):
    try:
        with os.scandir(localfs.resolve(root, path)[1]) as it:
            l = []
            for k, e in enumerate(it):
                if k > 300 or len(l) >= n:
                    break
                if not e.name.startswith(".") and localfs.kind_of(e.name) in ("image", "video") and e.is_file():
                    l.append({"rel": f"{path}/{e.name}".strip("/"), "kind": localfs.kind_of(e.name)})
            return l
    except (OSError, ValueError):
        return []


def taken(server, dest, names):
    """Welche Namen gibt es im Ziel auf dem Server schon?"""
    j = server.json("GET", "/api/fm/list?" + urllib.parse.urlencode({"root": dest.get("root"), "path": dest.get("path") or "", "hidden": 1}))
    have = {x["name"] for x in j.get("items") or []}
    return [n for n in names if n in have]


def ort(root, path):
    """„Downloads › Bilder“ statt Kennung und Pfad."""
    n = next((x["name"] for x in localfs.roots() if x["id"] == root), "") if localfs.is_local(root) else "Server"
    return " › ".join([n or "Laptop", *[x for x in path.split("/") if x]])


def base(i):
    return i["path"].rstrip("/").rsplit("/", 1)[-1]


# ---------- Aufträge dieses Geräts lassen sich anhalten
_add, _public = jobs.Job.add, jobs.Job.public


def add(self, n):
    while getattr(self, "halt", False) and not self.cancel:
        time.sleep(.2)
    _add(self, n)


def public(self):
    d = _public(self)
    if getattr(self, "halt", False) and d["state"] == "läuft":
        d.update(state="pausiert", speed=0)
    return d


jobs.Job.add, jobs.Job.public = add, public


# ---------- Was genau läuft: jede Datei eines Auftrags dieses Geräts mit ihrem Stand, und die Geschwindigkeit der letzten Sekunden
def mein():
    """Der Auftrag, für den dieser Faden arbeitet."""
    n = threading.current_thread().name
    return jobs.JOBS.get(n[4:]) if n.startswith("job-") else None


def dazu(name, size):
    j = mein()
    if j and len(getattr(j, "dateien", ())) < 20000:
        j.__dict__.setdefault("dateien", []).append({"name": name, "size": size, "done": 0, "state": "wait"})


def mit(name, size, f):
    """Eine Datei überträgt sich: Stand mitschreiben."""
    j = mein()
    if not j:
        return f()
    l = j.__dict__.setdefault("dateien", [])
    ab = getattr(j, "an", 0)
    i = next((i for i in range(ab, len(l)) if l[i]["state"] == "wait" and (l[i]["name"] == name or l[i]["name"].endswith("/" + name))), -1)
    if i < 0:
        l.append({"name": name, "size": size, "done": 0, "state": "wait"})
        i = len(l) - 1
    d, j.an = l[i], i if i == ab else ab   # sie kommen der Reihe nach dran
    d["state"], j.jetzt = "run", (d, j.bytes)
    try:
        r = f()
        d.update(state="done", done=size)
        return r
    except jobs.Cancelled:
        d["state"] = "skip"
        raise
    except Exception as err:
        d.update(state="err", error=str(err))
        raise


_walk, _copy, _down, _up = localfs._walk_local, localfs._copy, conn.Server.download, conn.Server.upload


def groesse(f):
    try:
        return os.path.getsize(f)
    except OSError:
        return 0


def walk(full):
    for f in _walk(full):
        dazu(os.path.relpath(f, os.path.dirname(full)), groesse(f))
        yield f


def kopie(src, dst, j):
    return mit(os.path.basename(src), groesse(src), lambda: _copy(src, dst, j))


def laden(self, root, path, dest, progress=None):
    return mit(path.rsplit("/", 1)[-1], 0, lambda: _down(self, root, path, dest, progress))


def senden(self, local, root, path, name=None, overwrite=True, progress=None):
    def los():
        """Das letzte Stück meldet die Grundlage nicht, kleine Dateien zählten darum gar nicht mit."""
        da = [0]

        def zaehl(n):
            da[0] += n
            progress(n)
        r = _up(self, local, root, path, name, overwrite, progress and zaehl)
        if progress and groesse(local) > da[0]:
            progress(groesse(local) - da[0])
        return r
    return mit(os.path.basename(local), groesse(local), los)


localfs._walk_local, localfs._copy, conn.Server.download, conn.Server.upload = walk, kopie, laden, senden
VON = {}   # Auftrag → woher und wie viele


def stand(d):
    """Auftrag dieses Geräts mit allem, was das Übertragungsfenster zeigt."""
    j = jobs.JOBS.get(d["id"])
    if not j:
        return d
    now, l = time.time(), j.__dict__.setdefault("takte", [])
    if not l or now - l[-1][0] > .4:
        l.append((now, j.bytes))
        del l[:-12]
    alt = next((x for x in l if now - x[0] < 4), l[-1])
    if d["state"] == "läuft" and now - alt[0] > .8:
        d["speed"] = int((j.bytes - alt[1]) / (now - alt[0]))
    a = getattr(j, "jetzt", None)
    if a and a[0]["state"] == "run":
        a[0]["done"] = min(a[0]["size"] or 1 << 60, j.bytes - a[1])
        d["current"] = a[0]["name"]
    d.update(von=VON.get(d["id"], ("", ""))[0], ziel=VON.get(d["id"], ("", ""))[1], namen=getattr(j, "namen", [d["name"]]))
    return d


def jobdateien(l):
    """Höchstens 300 Zeilen, rund um die laufende Datei."""
    i = next((i for i, x in enumerate(l) if x["state"] == "run"), None)
    ab = 0 if i is None or len(l) <= 300 else max(0, min(len(l) - 300, i - 20))
    return {"files": l[ab:ab + 300], "offset": ab, "total": len(l)}


ZURUECK = {}   # Auftrag → wie er sich zurücknehmen lässt


def frisch():
    STATE.bump(files=True)


def melde(d, jid):
    """Zurücknehmen merken, die letzten hundert reichen."""
    ZURUECK[jid] = d
    for k in list(ZURUECK)[:-100]:
        del ZURUECK[k]


class Handler(httpd.Handler):
    def _geraet(self, method, u):
        """Marktplatz und Maschinen: weiter an den Dienst dieses Geräts (osserver.py). Der Schlüssel bleibt hier."""
        q = [(k, v) for k, v in urllib.parse.parse_qsl(u.query) if k != "vk"]
        try:
            key = (Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os/key").read_text().strip()
            c = http.client.HTTPConnection("127.0.0.1", 8790, timeout=60)
            c.request(method, "/x" + urllib.parse.quote(u.path) + "?" + urllib.parse.urlencode(q), self._body() if method == "POST" else None,
                      {"Host": "localhost:8790", "Cookie": "rpos=" + key, "Sec-Fetch-Site": "same-origin", "Content-Type": "application/json"})
            r = c.getresponse()
            d, art = r.read(), r.getheader("Content-Type") or "application/octet-stream"
            c.close()
        except (OSError, http.client.HTTPException):
            return self._json(503, {"error": "Der Dienst des Laptops startet gerade neu"})
        self.send_response(r.status)
        self.send_header("Content-Type", art)
        self.send_header("Content-Length", str(len(d)))
        self.end_headers()
        self.wfile.write(d)

    def _route(self, method):
        u = urllib.parse.urlsplit(self.path)
        if u.path.startswith("/os/"):
            return self._ok() and self._geraet(method, u) or None
        if not u.path.startswith("/x/"):
            return super()._route(method)
        if not self._ok():
            return None
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        try:
            b = json.loads(self._body() or b"{}") if method == "POST" else {}
            if u.path == "/x/bild":
                return self._file(self.A.medien.bild(q))
            return self._json(200, self.extra(method, u.path[3:], q, b))
        except archiv.Kennwort as e:
            return self._json(400, {"error": str(e), "kennwort": True})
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
            return {"rev": rev, "dateien": STATE.files, "online": bool(S.resolve()), "gekoppelt": A.s.paired, "server": A.s.get("server") or "Server", "jobs": A.all_jobs(), "zugleich": A.zugleich, "verlauf": [{**{k: v for k, v in x.items() if k != "dateien"}, "zurueck": i in ZURUECK and x["state"] == "fertig"} for i, x in reversed(list(A.verlauf.items()))], "meldungen": [m for m in A.ui.notes if time.time() - m[0] < 30]}
        M = A.medien
        if p == "papiere" and method == "GET":
            return A.papiere.frage(q)
        if p == "papieretu" and method == "POST":
            return A.papiere.tu(b)
        if method == "GET" and p in ("fotos", "alben", "plex", "mitgenommen"):
            return M.liste(q.get("path") or "alle", q.get("stand", "")) if p == "fotos" else M.alben(q["path"]) if p == "alben" else M.plex(q) if p == "plex" else M.da()
        if p == "bereich" and method == "POST":   # einen Bereich zeigen, den es nur auf der Startseite gibt, etwa die Apps des Servers
            r = subprocess.run(["gdbus", "call", "--session", "--timeout", "4", "--dest", "org.raidpool.Shell", "--object-path", "/org/raidpool/Shell", "--method", "org.raidpool.Shell.Open",
                                json.dumps({"key": str(b["key"]), "arg": b.get("arg") or {}})], capture_output=True, text=True, timeout=8, check=False)
            if r.returncode:
                raise ValueError("Die Startseite antwortet nicht")
            return {"ok": True}
        if method == "POST" and p in ("herz", "plextu", "mitnehmen", "fotosweg"):
            return {"fotosweg": M.loeschen, "herz": M.herz, "plextu": M.tu, "mitnehmen": M.mitnehmen}[p](b)
        if p == "orte":
            return {**self._roots(), **{k: load_json(MINE, {}).get(k, v) for k, v in (("favoriten", []), ("typen", {}))}}
        if p == "merken" and method == "POST":
            d = load_json(MINE, {})
            d.update({k: b[k] for k in ("favoriten", "ansicht", "typen") if k in b})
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
        if p == "fuerdialog" and method == "POST":
            return {"pfade": [fuer_dialog(S, A, x, b["art"]) for x in b["items"]]}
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
            A.verlauf.clear()
            if S.resolve():
                S.json("POST", "/api/fm/clear_done", {})
            STATE.bump()
            return {"ok": True}
        if p == "angaben":   # Eigenschaften einer Datei oder eines Ordners
            r, w = q["root"], q.get("path", "")
            d = S.json("GET", "/api/fm/info?" + urllib.parse.urlencode({"root": r, "path": w})) if not localfs.is_local(r) else localfs.info(r, w)
            if localfs.is_local(r) and not d.get("dir"):
                try:
                    d.update(merkmale.genau(localfs.resolve(r, w)[1], d.get("kind")))
                except Exception:  # noqa: BLE001  – dann eben ohne
                    pass
            return d
        if p == "blick" and method == "POST":   # die ersten Bilder in einem Ordner, für seine Kachel
            if not localfs.is_local(b["root"]):
                return {"peek": (S.json("POST", "/api/fm/peek", {"root": b["root"], "paths": b["paths"][:150]}).get("peek") or {}) if S.resolve() else {}}
            return {"peek": {w: blick(b["root"], w) for w in b["paths"][:150]}}
        if p == "playlists":
            eigene = load_json(MINE, {}).get("playlists", [])
            return {"playlists": eigene + [{**x, "server": True} for x in (S.json("GET", "/api/fm/playlists").get("playlists") or [] if S.resolve() else [])]}
        if p == "playlist" and method == "POST":
            return self.playlist(b)
        if p == "jobdateien":
            i = q["id"]
            if i.startswith("L"):
                j = jobs.JOBS.get(i)
                return jobdateien(getattr(j, "dateien", [])) if j else A.verlauf.get(i, {}).get("dateien") or jobdateien([])
            return S.json("GET", "/api/fm/job_files?" + urllib.parse.urlencode({"id": i, "offset": -1, "limit": 300}))
        if p == "schreibt":   # wohin der Server neue Dateien gerade legt: schneller Zwischenspeicher oder gleich auf die Platten
            return S.json("GET", "/api/fm/writestate?" + urllib.parse.urlencode({"root": q["root"]}))
        if p in ("vorrang", "zugleich") and method == "POST":
            r = S.json("POST", "/api/fm/move_up", {"id": b["id"]}) if p == "vorrang" else S.json("POST", "/api/fm/parallel", {"on": bool(b["an"])})
            NEU.set()
            return r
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
        if p == "packen" and method == "POST":
            if localfs.is_local(b["root"]):
                return archiv.pack(b["root"], b.get("path", ""), b["names"], b["name"], b.get("format", "zip"), b.get("password") or "", frisch)
            return self.lang("zip", b["name"], lambda: S.json("POST", "/api/fm/compress", b, timeout=7200))
        if p == "entpacken" and method == "POST":
            return self.entpacke(b)
        if p == "anhalten" and method == "POST":
            an = bool(b.get("an"))
            for j in jobs.JOBS.values():
                if b.get("alle") or j.id == b.get("id"):
                    j.halt = an
            if S.resolve() and (b.get("alle") or not str(b.get("id")).startswith("L")):
                S.json("POST", "/api/fm/pause", {"all": True, "on": an} if b.get("alle") else {"id": b["id"], "on": an})
            NEU.set()
            STATE.bump()
            return {"ok": True}
        if p == "zuruecknehmen" and method == "POST":
            return self.nimm_zurueck(str(b["id"]))
        if p == "merkmale":
            return self.merkmale(q)
        if p == "sammlung":   # Fotos oder Medien eines Ordners und aller darunter, mit Aufnahmedatum
            d = localfs.media(q["root"], q.get("path", ""), q.get("recursive", "1") != "0", q.get("kinds"))
            top = localfs.resolve(q["root"], "")[1]
            m, fehlt = merkmale.von([(x["path"], os.path.join(top, x["path"])) for x in d["items"]], STATE.bump)
            for x in d["items"]:
                x.update({("duration" if k == "dur" else k): v for k, v in m.get(x["path"], {}).items()})
            return {**d, "pending": int(fehlt)}
        if p == "auswerfen" and method == "POST":
            r = subprocess.run(["gio", "mount", "-u", localfs.resolve(b["root"], "")[1]], capture_output=True, text=True, check=False, timeout=60)
            if r.returncode:
                raise ValueError("Das Laufwerk wird noch benutzt" if "busy" in r.stderr else r.stderr.strip()[-200:] or "Auswerfen hat nicht geklappt")
            frisch()
            return {"ok": True}
        if p == "links":
            d = S.json("GET", "/api/links")
            return {"links": [x for x in d.get("links") or [] if f"pool:{x.get('pool')}" == q["root"] and x.get("path", "") == q.get("path", "")], "tage": (d.get("cfg") or {}).get("default_days") or 0}
        if p == "link" and method == "POST":
            return S.json("POST", "/api/links/delete", {"id": b["weg"]}) if b.get("weg") else S.json("POST", "/api/links/create", b)
        raise ValueError("Das kennt der Dateidienst nicht")

    def playlist(self, b):
        """Speichern oder löschen. Liegt alles auf dem Server, kennt sie dort auch die Webseite, sonst bleibt sie auf diesem Laptop."""
        S, d = self.A.server, load_json(MINE, {})
        l = d.get("playlists", [])
        if b.get("weg"):
            if not any(x["id"] == b["weg"] for x in l):
                return S.json("POST", "/api/fm/playlist_delete", {"id": b["weg"]})
            d["playlists"] = [x for x in l if x["id"] != b["weg"]]
        else:
            name, items = str(b.get("name") or "").strip()[:80], [{k: str(x.get(k) or "") for k in ("root", "path", "name")} for x in b.get("items") or []][:2000]
            if not name or not items:
                raise ValueError("Die Playlist braucht einen Namen und mindestens einen Titel")
            if S.resolve() and not any(localfs.is_local(x["root"]) for x in items):
                return S.json("POST", "/api/fm/playlist", {"name": name, "items": items})
            d["playlists"] = [*l, {"id": f"l{time.time_ns():x}", "name": name, "items": items}]
        save_json(MINE, d)
        return {"ok": True}

    def lang(self, kind, name, f):
        """Arbeit des Servers, die erst am Ende antwortet, als Auftrag zeigen."""
        job = jobs.Job(kind, name, dest="Server")

        def run(_j):
            try:
                f()
            finally:
                frisch()
        job.run(run)
        return {"ok": True, "local": job.id}

    def entpacke(self, b):
        S, mode = self.A.server, b.get("mode") or "folder"
        ziel, pw = b.get("dest") or {}, b.get("password") or ""
        if localfs.is_local(b["root"]) and (mode != "to" or localfs.is_local(ziel.get("root"))):
            return archiv.unpack(b["root"], b["path"], mode, localfs.resolve(ziel["root"], ziel.get("path", ""))[1] if mode == "to" else "", pw, frisch)
        if localfs.is_local(b["root"]) or mode == "to" and localfs.is_local(ziel.get("root")):
            raise ValueError("Archiv und Ziel müssen beide auf dem Laptop oder beide auf dem Server liegen")
        r = S.json("POST", "/api/fm/extract", {"root": b["root"], "path": b["path"], "mode": mode, "password": pw or None, "dest_root": ziel.get("root"), "dest_path": ziel.get("path")}, timeout=7200)
        if r.get("need_password") or r.get("password"):
            raise archiv.Kennwort(falsch=bool(pw))
        frisch()
        return r

    def merkmale(self, q):
        """Aufnahmedatum, Abmessungen und so weiter für die Dateien eines Ordners."""
        root, path = q["root"], q.get("path", "")
        if not localfs.is_local(root):
            return self.A.server.json("GET", "/api/fm/meta?" + urllib.parse.urlencode({"root": root, "path": path, "want": q.get("want", "media")}))
        d = localfs.resolve(root, path)[1]
        out, fehlt = merkmale.von([(n, os.path.join(d, n)) for n in sorted(os.listdir(d)) if not n.startswith(".")], frisch)
        return {"items": out, "pending": int(fehlt)}

    def nimm_zurueck(self, jid):
        S, d = self.A.server, ZURUECK.get(jid)
        if not d:
            raise ValueError("Das lässt sich nicht mehr zurücknehmen")
        if next((j["state"] for j in self.A.all_jobs() if j["id"] == jid), "") in ("läuft", "wartet", "pausiert"):
            raise ValueError("Das läuft noch. Nimm es zurück, wenn es fertig ist")
        if d["op"] == "server":
            r = S.json("POST", "/api/fm/undo", {"id": jid})
        elif d["op"] == "copy":   # die Kopien in den Papierkorb
            for root, paths in gruppen([z for _q, z in d["paare"]]).items():
                if localfs.is_local(root[0]):
                    localfs.delete(root[0], [x for x in paths if os.path.lexists(localfs.resolve(root[0], x, False)[1])])
                else:
                    S.json("POST", "/api/fm/delete", {"root": root[0], "paths": paths})
            r = {"ok": True}
        else:   # zurück an den alten Platz, auch unter dem alten Namen
            fern = []
            for (qr, qp), (zr, zp) in d["paare"]:
                if localfs.is_local(qr) and localfs.is_local(zr):
                    a, z = localfs.resolve(zr, zp, False)[1], localfs.resolve(qr, qp, False)[1]
                    if not os.path.lexists(a):
                        raise ValueError(f"„{os.path.basename(zp)}“ liegt nicht mehr dort")
                    if os.path.lexists(z):
                        raise ValueError("Am alten Platz liegt schon etwas mit diesem Namen")
                    os.makedirs(os.path.dirname(z), exist_ok=True)
                    shutil.move(a, z)
                else:
                    fern.append(((qr, qp.rpartition("/")[0]), {"root": zr, "path": zp}))
            for ziel in dict.fromkeys(z for z, _i in fern):
                self.move({"op": "move", "items": [i for z, i in fern if z == ziel], "dest": {"root": ziel[0], "path": ziel[1]}, "conflict": "rename", "still": True})
            r = {"ok": True}
        ZURUECK.pop(jid, None)
        frisch()
        return r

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
            paare = self.paare(items, dest, conflict) if not b.get("still") else []
            r = localfs.transfer(A.server, d)
            if j := jobs.JOBS.get(r.get("local")):
                j.namen = [base(i) for i in items][:20]
                VON[j.id] = (ort(items[0]["root"], items[0]["path"].rpartition("/")[0]), ort(dest["root"], dest["path"]))
                if v := A.verlauf.get(j.id):   # war schon fertig, bevor das hier stand
                    v.update(von=VON[j.id][0], ziel=VON[j.id][1], namen=j.namen)
                for k in list(VON)[:-60]:
                    del VON[k]
            if r.get("local") and paare:
                melde({"op": b["op"], "paare": paare}, r["local"])
                r["zurueck"] = r["local"]
        else:
            r = A.server.json("POST", "/api/fm/transfer", d)
            if r.get("job") and not b.get("still"):
                melde({"op": "server"}, r["job"])
                r["zurueck"] = r["job"]
        NEU.set()
        STATE.bump()
        return r


    def paare(self, items, dest, conflict):
        """Woher und wohin, zum Zurücknehmen. Was etwas ersetzt, lässt sich nicht zurücknehmen und fehlt darum."""
        out, neu = [], set()
        hier = localfs.is_local(dest["root"])
        d = localfs.resolve(dest["root"], dest["path"])[1] if hier else ""
        da = set(os.listdir(d)) if hier else set(taken(self.A.server, dest, [base(i) for i in items])) if conflict != "ask" else set()
        for i in items:
            n = base(i)
            if n in da | neu:
                if conflict != "rename" or not hier:
                    continue
                n = os.path.basename(localfs.unique(os.path.join(d, n)))
                if n in neu:
                    continue
            neu.add(n)
            out.append(((i["root"], i["path"]), (dest["root"], f"{dest['path']}/{n}".strip("/"))))
        return out


def gruppen(l):
    g = {}
    for root, path in l:
        g.setdefault((root,), []).append(path)
    return g


class App(httpd.App):
    def start(self, port=0):
        me = self

        class H(Handler):
            A = me
        srv = ThreadingHTTPServer(("127.0.0.1", port), H)
        srv.handle_error = lambda *_: None if isinstance(sys.exc_info()[1], ConnectionError) else ThreadingHTTPServer.handle_error(srv, *_)   # ein Fenster ist zu, bevor sein Bild fertig war
        srv.daemon_threads = True
        self.port = srv.server_address[1]
        self.ui, self.seen, self.far, self.was, self.verlauf = Ui(), {}, [], {}, {}
        self.zugleich = False
        self.host = Wirt(self, self.ui)
        self.medien = medien.Medien(self, lambda *_: STATE.bump(files=True))
        self.papiere = papiere.Papiere(self.server, lambda: [(r["id"], r["path"]) for r in localfs.roots() if r["id"] in ("local:documents", "local:desktop", "local:downloads")])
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
        l = [stand({**j, "wo": "laptop"}) for j in jobs.snapshot()] + self.far
        for j in l:   # Fertiges verschwindet nach ein paar Sekunden, im Verlauf bleibt es stehen
            if j["state"] in DONE and j["kind"] != "open":
                self.verlauf.setdefault(j["id"], {**j, "speed": 0, "t": time.time(), "dateien": jobdateien(getattr(jobs.JOBS.get(j["id"]), "dateien", []))})
        for k in list(self.verlauf)[:-30]:
            del self.verlauf[k]
        return l

    def auftraege(self):
        d = self.server.json("GET", "/api/fm/jobs", timeout=8)
        self.zugleich = bool(d.get("parallel"))
        return d

    def watch(self):
        """Aufträge des Servers holen und fertige melden, damit die Ordner sich auffrischen."""
        while True:
            try:
                far = [{"id": j["id"], "kind": j.get("op") or j.get("kind") or "copy", "name": j.get("name") or (j.get("names") or ["Auftrag"])[0], "dest": j.get("dest_name") or "Server", "bytes": j.get("bytes") or 0,
                        "total": j.get("total") or 0, "files": j.get("files") or 0, "total_files": j.get("total_files") or 0, "state": j.get("state"), "error": j.get("error"), "speed": j.get("speed") or 0, "wo": "server", "current": j.get("current") or "", "von": j.get("src_label") or "", "ziel": j.get("dest_label") or "",
                        "namen": (j.get("names") or [])[:20], "anzahl": len(j.get("names") or []), "platz": j.get("queue_pos") or 0, "grund": j.get("wait_reason") or "", "ort": j.get("dest_root") or ""}
                       for j in self.auftraege().get("jobs") or []] if self.server.resolve() else []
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
