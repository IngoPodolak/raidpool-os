"""Startseite mit nachgestelltem Gerät, nur für Bilder und Klicktests."""
import asyncio, json, os, sys, tempfile  # noqa: E401
from pathlib import Path
os.environ["XDG_DATA_HOME"] = tempfile.mkdtemp()
H = Path(os.environ.setdefault("RPOS_DEMO_HOME", tempfile.mkdtemp()))
os.environ.update(HOME=str(H), XDG_CONFIG_HOME=str(H / ".config"), XDG_CACHE_HOME=str(H / ".cache"))
from PIL import Image  # noqa: E402
(H / ".config").mkdir()
(H / ".config/user-dirs.dirs").write_text("".join(f'XDG_{k}_DIR="$HOME/{v}"\n' for k, v in {"DESKTOP": "Schreibtisch", "DOWNLOAD": "Downloads", "DOCUMENTS": "Dokumente", "MUSIC": "Musik", "PICTURES": "Bilder", "VIDEOS": "Videos"}.items()))
for d in ("Schreibtisch", "Downloads", "Dokumente/Rechnungen", "Musik/Album Eins", "Bilder/Urlaub 2026", "Bilder/Garten", "Videos/Familie"):
    (H / d).mkdir(parents=True)
for i in range(24):
    f = H / ("Bilder/Urlaub 2026" if i % 3 else "Bilder/Garten") / f"DJI_{i:04}.jpg"
    Image.linear_gradient("L").resize((640, 420)).convert("RGB").point(lambda x, i=i: min(255, int(x * (0.4 + (i * 37 % 60) / 100)) + i * 5)).save(f)
    os.utime(f, (1798600000 - i * 86400 * 6,) * 2)
(H / "Dokumente/Rechnungen/Rechnung Strom.pdf").write_bytes(b"%PDF-1.4\n%%EOF")
(H / "Dokumente/Notizen.txt").write_text("Einkaufen")
for i in range(1, 6):
    (H / f"Musik/Album Eins/0{i} Lied {i}.mp3").write_bytes(b"ID3" + bytes(3000 * i))
(H / "Videos/Familie/Garten.mp4").write_bytes(bytes(90000))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import osserver as o  # noqa: E402
if os.environ.get("KAL"):
    sys.path.insert(0, str(Path(__file__).parent))
    import fake_kal
    fake_kal.faelsche(o.Kalender)
if os.environ.get("WERK"):   # angemeldet bei einem nachgestellten Server
    sys.path.insert(0, str(Path(__file__).parent))
    import fake_werk
    fake_werk.faelsche(o.Werk, o.OsStart)
    _gehe = o.Werk.gehe

    async def gehe(self, q, was):
        q["mit"] = {**q["mit"], "refresh": "x"}
        return await _gehe(self, q, was)
    o.Werk.gehe = gehe
if os.environ.get("MAIL"):   # angemeldet bei einem nachgestellten Gmail, siehe fake_gmail.py
    _user = o.server.Tube.user

    async def user(self, s):
        u = await _user(self, s)
        u.update(refresh="x", mail=True, access="x", until=9e12)
        return u
    o.server.Tube.user = user
A = [("Google Chrome", "Network", "google-chrome", "#5aa2ff"), ("VLC", "AudioVideo", "vlc", "#ff8a3c"), ("ArtCraft", "Graphics", "palette", "#ff7eb0"), ("WordCraft", "Office", "file-document-outline", "#5aa2ff"), ("LibreOffice Calc", "Office", "table-large", "#5fd08a"), ("Netflix", "AudioVideo", "netflix", "#f0605e"), ("YouTube", "AudioVideo", "youtube", "#f0605e"), ("RAIDPool Dateien", "Utility", "folder", "#ffb060"), ("Rechner", "Utility", "calculator", "#a98bff"), ("Steam", "Game", "steam", "#8d919b"), ("Spotify", "AudioVideo", "spotify", "#5fd08a"), ("Terminal", "System", "console", "#5a6274")]
CALLS = []
exec((Path(__file__).parent / "fake_flathub.py").read_text(), {})
import store  # noqa: E402
store.ROOT = Path("/tmp/fh")
HAVE = {"org.gimp.GIMP"}
UPD = {"at": 1798620000, "list": [{"k": "own", "id": "raidpool-os", "n": "RAIDPool OS und Startseite", "from": "0.2.0-0.15.1", "to": "0.2.1-0.16.0"}, {"k": "app", "id": "org.gimp.GIMP", "n": "GIMP", "from": "", "to": "3.2.2"}, *[{"k": "sys", "id": n, "n": n, "from": "1", "to": "2"} for n in ("libc6", "openssl", "firefox")]], "job": {"state": "", "reboot": False}}


async def installed(self): return HAVE  # noqa: E704


async def change(self, i, on):
    CALLS.append(["store", i, on])
    (HAVE.add if on else HAVE.discard)(i)


async def paket(self, i, art, name, on):
    CALLS.append(["paket", i, art, name, on])
    (DEB.add if on else DEB.discard)(name)
DEB = {"inkscape"}


async def da(self): return DEB  # noqa: E704


async def genau(self, pkg): return {"v": "2.10.36-3build4", "gr": 5_400_000}  # noqa: E704
store.Store.installed, store.Store.change, store.Store.paket = installed, change, paket
store.fassung.YAML, store.fassung.Pakete.da, store.fassung.Pakete.genau = [Path("/tmp/fh/yaml")], da, genau
store.fassung.SNAPD = Path("/tmp/fh/appstream.xml.gz")
store.fassung.snap = lambda n, ids: {"k": "snap", "id": "gimp", "v": "3.2.0", "gr": 320_000_000, "von": "Snapcrafters", "on": False, "app": "gimp_gimp.desktop"} if n == "GIMP" else None
UPD["stands"] = [{"id": "20261230-180500", "at": 1798650300, "why": "Vor dem Update", "v": "0.2.4-0.23.3"}, {"id": "20261228-091200", "at": 1798445520, "why": "Vor dem Update", "v": "0.2.2-0.22.0"}]
o.updates = lambda: UPD
CL = {"have": False, "app": "claude-desktop.desktop", "job": "", "look": False}
o.claude = type("C", (), {"state": staticmethod(lambda: CL), "look": staticmethod(lambda on: CL.update(look=on))})


async def hello(): return {"cams": [{"n": "Webcam 4K", "ext": True}, {"n": "Integrated Webcam", "ext": False}], "face": ["Integrated Webcam"], "job": {"state": ""}, "finger": True, "fingers": 2, "readers": [{"id": "0a5c:5843", "n": "Leser", "pkg": "x"}], "driver": "", "seen": [{"n": "Webcam 4K", "id": "413c:c015", "fm": ["MJPG", "NV12"], "ir": False}, {"n": "Webcam 4K", "id": "413c:c015", "fm": ["NV12"], "ir": True}]}  # noqa: E704
o.hello = hello


class Fake(o.Desk):
    def apps(self): return [{"id": n, "n": n, "s": "", "k": k, "i": i, "c": c} for n, k, i, c in A]  # noqa: E704
    def icon(self, i): return None  # noqa: E704
    def launch(self, i): CALLS.append(["launch", i])  # noqa: E704
    def shell(self, m, a=None):
        if m == "Ready" and os.environ.get("FERTIG"):   # echte Sitzung: die Meldung kommt wirklich an (start_check.py)
            import subprocess
            return subprocess.run(["gdbus", "call", "--session", "--dest", "org.raidpool.Shell", "--object-path", "/org/raidpool/Shell", "--method", "org.raidpool.Shell.Ready"], check=False)
        if m != "List": CALLS.append([m, a])  # noqa: E701
        return [json.dumps([{"id": 11, "title": "Bericht – WordCraft", "app": "WordCraft", "name": "WordCraft", "active": True, "min": False}, {"id": 12, "title": "Neuer Tab", "app": "Google Chrome", "name": "Chrome", "active": False, "min": True}, *([{"id": 13, "title": "raidpool-windows (1) – Virt Viewer", "app": "remote-viewer.desktop", "name": "Remote-Viewer", "active": False, "min": False}] if os.environ.get("RPOS_VM") else [])])]


async def state(): return {"battery": 82, "charging": False, "net": {"kind": "wifi", "name": "Zuhause"}, "volume": 45, "mute": False, "user": "Max"}  # noqa: E704
o.Desk, o.state = Fake, state


class S(o.OsStart):
    async def os(self, q, path):
        if path == "vm" and q.method == "GET":
            return o.web.json_response({"state": "load", "pct": 37})
        if path == "updates" and q.method == "POST":
            CALLS.append(["updates", (await q.json())["do"]])
            UPD["job"] = {"state": "run", "text": "Grundsystem", "pct": 40}
            return o.web.json_response({})
        if path == "quick" and q.method == "GET":
            return o.web.json_response({"bt": True, "btn": "Kopfhörer", "light": 74, "mode": "balanced", "modeName": "Ausgewogen", "night": False, "quiet": False})
        if path == "claude-da":
            CL["have"] = True
            return o.web.json_response({})
        if path == "calls":
            return o.web.json_response(CALLS)
        return await super().os(q, path)


SCR = [{"id": "eDP-1", "n": "Eingebaut", "inside": True, "now": 100, "steps": [100, 125, 150, 175, 200]}, {"id": "DP-3", "n": "DELL 27", "inside": False, "now": 150, "steps": [100, 125, 150, 175, 200, 250, 300]}]
o.screen.show = lambda _g: SCR


def scale(_g, i, p): next(x for x in SCR if x["id"] == i)["now"] = p  # noqa: E704
o.screen.change = scale
o.play = lambda url, name, cookie: CALLS.append(["play", url.split("?")[0], name, "rpos=" in cookie])
exec((Path(__file__).parent / "fake_vms.py").read_text(), {"o": o, "CALLS": CALLS})
s = S()
VID = [{"v": f"{n:_<11}"[:11], "t": t, "by": b, "c": "UCtest" + str(i), "at": f"2026-12-{28 - i:02}T10:00:00Z", "th": "", "s": 213 + i * 97, "live": i == 5, "n": 4321 * (i + 1) ** 3, "short": False, **({"pos": 80} if i == 1 else {})} for i, (n, t, b) in enumerate([("garten", "Garten im Winter vorbereiten", "Gartenkanal"), ("werkstatt", "Werkbank aus Resten bauen, Teil 2: Schubladen und Beschläge", "Holz und Leim"), ("lahm", "Brot backen ohne Kneten", "Küchenlabor"), ("werbung", "Sternenhimmel fotografieren", "Nachtlicht"), ("radtour", "Mit dem Rad ans Meer", "Unterwegs"), ("konzert", "Konzert aus der Kirche", "Musik live"), ("drohne", "Küste von oben", "Luftbild"), ("modellbau", "Kleine Lok, großer Dampf", "Modellbahn")])]


async def tube(q):
    p, base = q.query.get("p", "home"), {"key": True, "app": True, "me": "Max", "items": []}
    ch = [{"c": "UCtest" + str(i), "n": n, "th": ""} for i, n in enumerate(("Gartenkanal", "Holz und Leim", "Küchenlabor"))]
    return o.web.json_response(base | ({"parts": [["Weiterschauen", VID[1:2]], ["Neu in deinen Abos", VID]], "on": True} if p == "home" else {"channels": ch, "items": VID} if p == "subs" else {"lists": [{"id": "later", "t": "Später ansehen", "n": 2, "th": ""}, {"id": "PL1", "t": "Werkstatt", "n": 8, "th": ""}]} if p == "lists" else {"items": [{**x, "short": True, "s": 40} for x in VID]} if p == "shorts" else {"items": VID}))


async def spots(_q): return o.web.json_response({"spots": [{"a": 20, "b": 32, "k": "sponsor", "d": 213}, {"a": 60, "b": 70, "k": "selfpromo", "d": 213}], "chapters": [{"a": 0, "t": "Anfang"}, {"a": 50, "t": "Hauptteil"}, {"a": 150, "t": "Schluss"}], "info": {"text": "Alles über Beete im Winter.\n\n0:00 Anfang\n0:50 Hauptteil\n2:30 Schluss\n\nMehr auf https://example.com/garten", "n": 48210, "likes": 2310, "talks": 128, "at": "2026-12-28T10:00:00Z", "c": "UCtest0", "by": "Gartenkanal"}})  # noqa: E704


async def form(_q): return o.web.json_response({"r": 16 / 9})  # noqa: E704


async def talk(q):
    if q.method == "POST":
        d = await q.json()
        CALLS.append(["talk", d])
        return o.web.json_response({"item": {"id": "neu", "by": "@max", "th": "", "c": "", "t": d["text"], "n": 0, "at": "2027-01-01T12:00:00Z", "neu": False}})
    a = bool(q.query.get("parent"))
    return o.web.json_response({"items": [{"id": f"k{'a' if a else ''}{i:010}", "by": n, "th": "", "c": "", "t": t, "n": 412 - i * 90, "at": "2026-12-30T10:00:00Z", "neu": i == 1, "re": 0 if a else 2 - i, "kann": True} for i, (n, t) in enumerate([("@anna", "Der Tipp bei 1:12 mit dem Laub ist Gold wert."), ("@gartenfreund", "Sehr ausführlich erklärt. " * 12), ("@max", "Mehr davon bitte")][:2 if a else 3])], "next": "", "schreiben": True})
s.tube.talk = talk
s.tube.page, s.tube.spots, s.tube.form = tube, spots, form
print(s.key, flush=True)


async def los():
    post = asyncio.create_task(s.post.immer())  # noqa: F841
    await s.run()
asyncio.run(los())
