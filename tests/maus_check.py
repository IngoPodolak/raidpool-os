"""Maustasten, Menüs, Auswahlrahmen und Ziehen im Dateimanager.
Aufruf wie dateien_check.py, zusätzlich BILD=<Ordner>"""
import atexit
import os
import re
import shutil
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
PROG, R = os.environ["PROG"], Path(__file__).resolve().parent
H = Path.home()
S = H / "server"
for d in ("Schreibtisch", "Downloads", "Dokumente/Briefe", "Dokumente/Rechnungen 2026", "Bilder/Urlaub 2026", "Musik", "Videos"):
    (H / d).mkdir(parents=True, exist_ok=True)
for d in ("Medien/Filme", "Ablage", "Fotos/Garten", "Sicherung"):
    (S / d).mkdir(parents=True, exist_ok=True)
(H / ".config/user-dirs.dirs").write_text("".join(f'XDG_{k}_DIR="$HOME/{v}"\n' for k, v in {"DESKTOP": "Schreibtisch", "DOWNLOAD": "Downloads", "DOCUMENTS": "Dokumente", "MUSIC": "Musik", "PICTURES": "Bilder", "VIDEOS": "Videos"}.items()))
subprocess.run(["bash", "-c", f"for i in $(seq 1 9); do ffmpeg -loglevel error -y -f lavfi -i gradients=s=1200x800:seed=$i -frames:v 1 '{H}/Bilder/Urlaub 2026'/DJI_00$i.JPG; done; cp '{H}/Bilder/Urlaub 2026'/DJI_00[1-4].JPG '{S}/Fotos/Garten/'"], check=False)
for f in Path(os.environ["FILME"]).glob("Folge*"):
    shutil.copy(f, H / "Videos")
    shutil.copy(f, S / "Medien/Filme")
(H / "Dokumente/Notizen.txt").write_text("Einkaufen\n- Brot\n- Milch\n")
if os.environ.get("DOKUMENTE"):
    shutil.copytree(os.environ["DOKUMENTE"], H / "Dokumente", dirs_exist_ok=True)
(S / "Ablage/Plan.docx").write_bytes(bytes(50000))
(H / ".config/raidpool").mkdir(parents=True, exist_ok=True)
(H / ".config/raidpool/settings.json").write_text(json.dumps({"token": "geheim", "local": "http://127.0.0.1:18377", "server": "Zuhause"}))
A = H / ".local/share/applications"
A.mkdir(parents=True, exist_ok=True)
(A / "raidpool-dateien.desktop").write_text(f"[Desktop Entry]\nType=Application\nName=Dateien\nExec={PROG} dateien %U\nIcon=folder\nStartupWMClass=raidpool-dateien\n")
env = {**os.environ, "QT_QPA_PLATFORM": "wayland", "RAIDPOOL_STUMM": "1", "RAIDPOOL_MESSEN": os.environ.get("MESSEN", "1")}
RUN = [subprocess.Popen([sys.executable, str(R / "fake_server.py"), str(S), "18377"], env=env), subprocess.Popen(["/usr/bin/python3", str(R.parent / "desktop/lib/dateien.py")], env=env)]
atexit.register(lambda: [q.kill() for q in RUN])
ev("const C=imports.gi.Clutter; global._vk=C.get_default_backend().get_default_seat().create_virtual_device(C.InputDeviceType.KEYBOARD_DEVICE); 1")


def key(k, *mods):
    for s, l in ((1, [*mods, k]), (0, [k, *mods])):
        for x in l:
            ev(f"global._vk.notify_keyval(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.KEY_{x},{s});1")
    time.sleep(.35)


def text(t):
    for c in t:
        key({" ": "space", ".": "period"}.get(c, c))


def win():
    l = [w for w in wins().values() if "Dateien" in w["title"]]
    return next((w for w in l if w["active"]), l[0] if l else None)


def at(x, y): w = win(); return w["x"] + x, w["y"] + y  # noqa: E702, E704


def dbl(x, y):
    move(*at(x, y))
    time.sleep(.15)
    click()
    time.sleep(.06)
    click()
    time.sleep(.8)


err = open("/tmp/dateien.err", "w")
time.sleep(2)
p = subprocess.Popen([PROG, "dateien", str(H / "Dokumente")], env=env, stderr=err)
is_("Öffnet den gewünschten Ordner", soon(lambda: win() and win()["title"].startswith("Dokumente")))
time.sleep(3)
ev(f"Main.messageTray._banner&&Main.messageTray._expireNotification?.();1")
shot("d1_liste")
W = win()["w"]
X, Y0 = 22 + 232 + 12 + 10, 74 + 50 + 82   # erste Zeile der Liste

from PIL import Image


def b(n, s):
    ev(f"global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),{n},imports.gi.Clutter.ButtonState.{s})")
    time.sleep(.04)


PROBE = Path("/tmp/dateien.probe")
env["RAIDPOOL_PROBE"] = str(PROBE)


def q(code):
    """Im Fenster ausführen und das Ergebnis lesen."""
    a = Path(str(PROBE) + ".aus")
    a.unlink(missing_ok=True)
    (t := Path("/tmp/dateien.probe.neu")).write_text(code)
    t.rename(PROBE)
    soon(a.exists, 25)   # ohne Grafikkarte steht die Testsitzung manchmal ein paar Sekunden
    r = a.read_text() if a.exists() else "keine Antwort"
    if r.startswith(("FEHLER", "keine")):
        is_(r + " bei " + code[:80], False)
    return r


def offen(): return q("menue.visible") == "true"  # noqa: E704


def zieh(a, z, n=12):
    move(*a)
    time.sleep(.3)
    b(1, "PRESSED")
    for i in range(1, n + 1):
        move(a[0] + (z[0] - a[0]) * i / n, a[1] + (z[1] - a[1]) * i / n)
        time.sleep(.05)
    b(1, "RELEASED")
    time.sleep(1)


p.kill()
time.sleep(.5)
p = subprocess.Popen([PROG, "dateien", str(H / "Dokumente")], env=env, stderr=err)
soon(lambda: win())
time.sleep(3)
row, leer = (X + 200, Y0 + 20), (X + 300, Y0 + 400)
move(*at(X + 700, Y0 + 400))
time.sleep(.5)
for name, z in (("Datei", row), ("freie Fläche", leer)):
    for _ in range(3):
        move(*at(*z))
        time.sleep(.2)
        click()
        time.sleep(.5)
        is_(f"Linksklick auf {name} öffnet kein Menü", not offen())
    click(3)
    time.sleep(.5)
    is_(f"Rechtsklick auf {name} öffnet es", offen())
    key("Escape")
    time.sleep(.3)
    is_("Esc schließt es", not offen())
    click(3)
    time.sleep(.4)
    key("Escape")
move(*at(*leer))
zieh(at(*row), at(X + 340, Y0 + 300))
is_("In denselben Ordner gezogen: nichts passiert", p.poll() is None and (H / "Dokumente/Briefe").is_dir())
n = len(list((H / "Dokumente").iterdir()))
for _ in range(3):
    zieh(at(row[0], row[1] + 92), at(row[0] + 30, row[1]))
is_("Dateien in einen Ordner gezogen", p.poll() is None and len(list((H / "Dokumente").iterdir())) == n - 3)
p.kill()
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
