"""Prüft den Dateidienst mit einem Testserver. Aufruf: RPOS_CLIENT=<raidpool>/linux python3 tests/dienst_dateien.py"""
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path

R, T = Path(__file__).resolve().parents[1], Path(tempfile.mkdtemp())
H, S, X = T / "heim", T / "pool", T / "run"
for d in (H / "Dokumente/Briefe", H / "Bilder", S / "Medien/Filme", S / "Ablage", X, H / ".config/raidpool"):
    d.mkdir(parents=True)
(H / ".config/user-dirs.dirs").write_text('XDG_DOCUMENTS_DIR="$HOME/Dokumente"\nXDG_PICTURES_DIR="$HOME/Bilder"\n')
(H / "Dokumente/a.txt").write_text("hier")
(H / "Dokumente/Briefe/b.txt").write_text("brief")
(S / "Ablage/a.txt").write_text("server")
(S / "Medien/Filme/film.mkv").write_bytes(bytes(200000))
PORT = "18377"
(H / ".config/raidpool/settings.json").write_text(json.dumps({"token": "geheim", "local": f"http://127.0.0.1:{PORT}", "server": "Testserver"}))
env = {**os.environ, "HOME": str(H), "XDG_CONFIG_HOME": str(H / ".config"), "XDG_CACHE_HOME": str(H / ".cache"), "XDG_DATA_HOME": str(H / ".local/share"), "XDG_RUNTIME_DIR": str(X)}
far = subprocess.Popen([sys.executable, str(R / "tests/fake_server.py"), str(S), PORT], env=env)
time.sleep(1)
me = subprocess.Popen([sys.executable, str(R / "desktop/lib/dateien.py")], env=env)
BAD = []


def is_(t, v):
    print("ok  " if v else "FEHL", t, flush=True)
    if not v:
        BAD.append(t)


def soon(f, t=12):
    e = time.monotonic() + t
    while time.monotonic() < e:
        if f():
            return True
        time.sleep(.15)
    return False


f = X / "raidpool-dateien.json"
is_("Dienst startet", soon(f.exists))
is_("Zugang nur für den Benutzer lesbar", f.stat().st_mode & 0o77 == 0)
C = json.loads(f.read_text())


def call(p, body=None, key=True, **q):
    u = f"http://127.0.0.1:{C['port']}{p}?" + urllib.parse.urlencode({**q, **({"vk": C["key"]} if key else {})})
    try:
        with urllib.request.urlopen(urllib.request.Request(u, json.dumps(body).encode() if body is not None else None), timeout=40) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        t = e.read()
        return {"code": e.code, **(json.loads(t) if t[:1] == b"{" else {})}


def ls(root, path): return sorted(x["name"] for x in call("/web/api/fm/list", root=root, path=path).get("items", []))  # noqa: E704


try:
    is_("Ohne Schlüssel kein Zugriff", call("/x/orte", key=False)["code"] == 403)
    w = call("/x/warten")
    is_("Server erkannt", w["online"] and w["gekoppelt"] and w["server"] == "Testserver")
    o = [x["id"] for x in call("/x/orte")["roots"]]
    is_("Orte von Laptop und Server zusammen", {"local:documents", "local:home", "pool:p1", "immich"} <= set(o))
    is_("Serverordner lesen", ls("pool:p1", "") == ["Ablage", "Medien"])
    t = {"op": "copy", "items": [{"root": "local:documents", "path": "a.txt"}], "dest": {"root": "pool:p1", "path": "Ablage"}}
    is_("Gleicher Name auf dem Server wird gemeldet", call("/x/uebertragen", t).get("conflicts") == ["a.txt"])
    call("/x/uebertragen", {**t, "conflict": "rename"})
    is_("Beide behalten", soon(lambda: len(ls("pool:p1", "Ablage")) == 2) and (S / "Ablage/a.txt").read_text() == "server")
    call("/x/uebertragen", {**t, "conflict": "overwrite"})
    is_("Ersetzen", soon(lambda: (S / "Ablage/a.txt").read_text() == "hier"))
    call("/x/uebertragen", {"op": "copy", "items": [{"root": "pool:p1", "path": "Medien"}], "dest": {"root": "local:pictures", "path": ""}})
    is_("Ordner vom Server auf den Laptop", soon(lambda: (H / "Bilder/Medien/Filme/film.mkv").exists()))
    call("/x/uebertragen", {"op": "move", "items": [{"datei": str(H / "Dokumente/a.txt")}], "dest": {"root": "local:documents", "path": "Briefe"}})
    is_("Verschieben mit echtem Pfad", soon(lambda: (H / "Dokumente/Briefe/a.txt").exists() and not (H / "Dokumente/a.txt").exists()))
    call("/x/uebertragen", {"op": "copy", "items": [{"root": "local:documents", "path": "Briefe/b.txt"}], "dest": {"root": "local:documents", "path": "Briefe"}})
    is_("Kopie im selben Ordner", soon(lambda: (H / "Dokumente/Briefe/b (2).txt").exists()))
    call("/web/api/fm/delete", {"root": "local:documents", "paths": ["Briefe/b.txt"]})
    call("/web/api/fm/delete", {"root": "pool:p1", "paths": ["Ablage/a.txt"]})
    p = call("/x/papierkorb")["items"]
    is_("Gemeinsamer Papierkorb", {(x["name"], x["wo"]) for x in p} == {("b.txt", "laptop"), ("a.txt", "server")})
    call("/x/zurueckholen", {"items": p})
    is_("Zurückholen auf beiden Seiten", (H / "Dokumente/Briefe/b.txt").exists() and (S / "Ablage/a.txt").exists())
    call("/web/api/fm/delete", {"root": "local:documents", "paths": ["Briefe/b.txt"]})
    call("/x/rueckgaengig", {"root": "local:documents", "paths": ["Briefe/b.txt"]})
    is_("Löschen rückgängig", (H / "Dokumente/Briefe/b.txt").exists())
    call("/x/packen", {"root": "local:documents", "path": "", "names": ["Briefe"], "name": "Briefe.zip"})
    is_("Packen", soon((H / "Dokumente/Briefe.zip").exists))
    call("/x/entpacken", {"root": "local:documents", "path": "Briefe.zip"})
    is_("Entpacken in einen neuen Ordner", soon(lambda: (H / "Dokumente/Briefe (2)/Briefe/b.txt").exists()))
    import zipfile
    with zipfile.ZipFile(H / "Dokumente/boese.zip", "w") as z:
        z.writestr("../../raus.txt", "x")
    call("/x/entpacken", {"root": "local:documents", "path": "boese.zip"})
    time.sleep(1)
    is_("Archiv schreibt nie nach außen", not (H / "raus.txt").exists() and not (T / "raus.txt").exists())
    # Zurücknehmen
    D = H / "Dokumente"
    (D / "r").mkdir()
    (D / "x.txt").write_text("x")
    (D / "r/x.txt").write_text("schon da")
    t = {"items": [{"root": "local:documents", "path": "x.txt"}], "dest": {"root": "local:documents", "path": "r"}, "conflict": "rename"}
    r = call("/x/uebertragen", {**t, "op": "move"})
    is_("Verschoben unter neuem Namen", soon((D / "r/x (2).txt").exists))
    is_("Verschieben zurückgenommen, alter Name", soon(lambda: "error" not in call("/x/zuruecknehmen", {"id": r["zurueck"]})) and (D / "x.txt").read_text() == "x" and not (D / "r/x (2).txt").exists())
    is_("Nur einmal", call("/x/zuruecknehmen", {"id": r["zurueck"]}).get("code") == 400)
    r = call("/x/uebertragen", {**t, "op": "copy"})
    soon((D / "r/x (2).txt").exists)
    time.sleep(.3)
    call("/x/zuruecknehmen", {"id": r["zurueck"]})
    is_("Kopieren zurückgenommen", not (D / "r/x (2).txt").exists() and (D / "r/x.txt").exists() and (D / "x.txt").exists())
    r = call("/x/uebertragen", {**t, "op": "move", "dest": {"root": "pool:p1", "path": "Medien"}})
    is_("Auf den Server verschoben", soon(lambda: (S / "Medien/x.txt").exists() and not (D / "x.txt").exists()))
    time.sleep(.3)
    call("/x/zuruecknehmen", {"id": r["zurueck"]})
    is_("und zurück auf den Laptop", soon(lambda: (D / "x.txt").exists() and not (S / "Medien/x.txt").exists()))
    is_("Verlauf kennt Fertiges", any(x["name"] == "x.txt" for x in call("/x/warten")["verlauf"]))
    # Archive mit Kennwort
    for fmt, pw in (("7z", "sesam öffne"), ("zip", "sesam 7")):
        call("/x/packen", {"root": "local:documents", "path": "", "names": ["r"], "name": "geheim", "format": fmt, "password": pw})
        is_(f"{fmt} mit Kennwort", soon((D / f"geheim.{fmt}").exists))
        is_("fragt nach dem Kennwort", call("/x/entpacken", {"root": "local:documents", "path": f"geheim.{fmt}"}).get("kennwort"))
        (D / fmt).mkdir()
        call("/x/entpacken", {"root": "local:documents", "path": f"geheim.{fmt}", "password": "falsch", "mode": "to", "dest": {"root": "local:documents", "path": fmt}})
        is_("falsches Kennwort wird gemeldet", soon(lambda: any(j["state"] == "fehler" and "Kennwort" in (j["error"] or "") for j in call("/x/warten")["jobs"])))
        call("/x/aufraeumen", {})
        call("/x/entpacken", {"root": "local:documents", "path": f"geheim.{fmt}", "password": pw, "mode": "to", "dest": {"root": "local:documents", "path": fmt}})
        is_("Entpacken nach …", soon((D / fmt / "r/x.txt").exists) and not [x for x in (D / fmt).iterdir() if x.name.startswith(".")])
    call("/x/entpacken", {"root": "local:documents", "path": "Briefe.zip", "mode": "here"})
    is_("Hier entpacken", soon((D / "Briefe (3)").exists))
    # Anhalten
    (H / "Bilder/gross.bin").write_bytes(os.urandom(1 << 20) * 300)
    r = call("/x/packen", {"root": "local:pictures", "path": "", "names": ["gross.bin"], "name": "gross"})
    call("/x/anhalten", {"id": r["local"], "an": True})
    st = lambda: next((j for j in call("/x/warten")["jobs"] if j["id"] == r["local"]), {})  # noqa: E731
    is_("Angehalten", soon(lambda: st().get("state") == "pausiert"))
    b0 = st().get("bytes")
    time.sleep(1)
    is_("und steht", st().get("bytes") == b0)
    call("/x/anhalten", {"alle": True, "an": False})
    is_("Läuft weiter bis zum Ende", soon((H / "Bilder/gross.zip").exists, 60))
    # Merkmale und Links
    from PIL import Image
    im = Image.new("RGB", (640, 480))
    ex = im.getexif()
    ex[0x0132], ex[0x0110] = "2026:07:14 10:30:00", "Kamera X"
    im.save(H / "Bilder/foto.jpg", exif=ex)
    call("/x/merkmale", root="local:pictures")
    is_("Merkmale von Bildern", soon(lambda: call("/x/merkmale", root="local:pictures")["items"].get("foto.jpg", {}).get("camera") == "Kamera X"))
    is_("Link anlegen", call("/x/link", {"pool": "p1", "path": "Medien", "name": "Medien", "mode": "public", "perm": "r"})["url"].startswith("https://"))
    l = call("/x/links", root="pool:p1", path="Medien")["links"]
    call("/x/link", {"weg": l[0]["id"]})
    is_("und wieder löschen", len(l) == 1 and not call("/x/links", root="pool:p1", path="Medien")["links"])
    call("/x/offline", {"root": "pool:p1", "paths": ["Ablage"], "an": True})
    off = H / "RAIDPool offline/p1/Ablage/a.txt"
    is_("Serverordner offline verfügbar", soon(off.exists))
    is_("und so gekennzeichnet", soon(lambda: any(x["name"] == "Ablage" and x.get("dev") for x in call("/web/api/fm/list", root="pool:p1", path="").get("items", []))))
    rev = call("/x/warten")["rev"]
    far.terminate()
    far.wait()
    is_("Ausfall des Servers wird gemeldet", soon(lambda: not call("/x/warten", seit=rev)["online"], 50))
    is_("Ohne Server bleibt der Offline-Ordner lesbar", "a.txt" in ls("pool:p1", "Ablage"))
    off.write_text("unterwegs geändert")
    far = subprocess.Popen([sys.executable, str(R / "tests/fake_server.py"), str(S), PORT], env=env)
    is_("Wieder verbunden: Änderung kommt auf dem Server an", soon(lambda: (S / "Ablage/a.txt").read_text() == "unterwegs geändert", 60))
    a = call("/x/fotos", path="alle")
    is_("Fotos aus Immich", soon(lambda: len(call("/x/fotos", path="alle").get("items", [])) >= 120))
    time.sleep(1)
    a = call("/x/fotos", path="alle")
    is_("Unverändert kommt die Liste nicht noch einmal", call("/x/fotos", path="alle", stand=a["stand"]).get("gleich") is True)
    call("/x/herz", {"id": "foto-0020", "an": True})
    b = call("/x/fotos", path="alle", stand=a["stand"])
    is_("Herz ändert den Stand", next(x for x in b["items"] if x["imm"] == "foto-0020")["fav"])
    x = next(x for x in b["items"] if x["imm"] == "foto-0021")
    call("/x/fotosweg", {"items": [{"imm": x["imm"], "immpfad": x["immpfad"].rsplit("/", 1)[0] + "/falscher Name.JPG", "root": x["root"], "path": x["path"], "hier": ""}]})
    weg = {y["imm"] for y in call("/x/fotos", path="alle")["items"] if y.get("imm")}
    is_("Löschen geht nach der Kennung, nicht nach dem Namen", "foto-0021" not in weg and len(weg) == 119)
    is_("Unbekannte Liste abgelehnt", call("/x/alben", path="../etc").get("code") == 400 and call("/x/bild", art="imm", id="../x").get("code") == 400)
    is_("Plex", call("/x/plex", was="browse", sec="1", sort="titleSort")["total"] == 18 and call("/x/plex", was="browse", sec="1", sort="titleSort", schnell="1")["alt"])
finally:
    me.terminate()
    far.terminate()
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
