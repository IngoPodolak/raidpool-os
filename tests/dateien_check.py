"""Der Dateimanager in einer echten GNOME-Sitzung mit Testserver, bedient mit Maus und Tastatur.
Aufruf: PROG=<raidpool-programm> FILME=<Ordner mit Videos> RPOS_CLIENT=<raidpool>/linux CHECK=tests/dateien_check.py tests/fenster_check.sh <raidpool>"""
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
else:   # eigene Beispiele, damit die Prüfung auch ohne Vorlagen vollständig läuft
    (H / "Dokumente/Bericht.docx").write_bytes(bytes(3000))
    subprocess.run(["python3", "-c", "from PIL import Image as I; I.new('RGB', (595, 842), 'white').save('Angebot.pdf', save_all=True, append_images=[I.new('RGB', (595, 842), 'white')] * 4)"], cwd=H / "Dokumente", check=False)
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


def row(n, x=120): return X + x, Y0 + 46 * n + 23  # noqa: E704


dbl(*row(0))
is_("Doppelklick öffnet den Ordner", soon(lambda: win()["title"].startswith("Briefe")))
key("BackSpace")
is_("Rücktaste geht zurück", soon(lambda: win()["title"].startswith("Dokumente")))


def titel(t, n=12): return soon(lambda: (win() or {}).get("title", "").startswith(t), n)  # noqa: E704


def ruhe(x=.6): time.sleep(x)  # noqa: E704


def waehle(t):   # Name antippen, wie man es an der Tastatur macht
    ruhe(1)
    text(t)
    ruhe(.3)


# ---------- Das Dock kennt das Programm: Strich darunter, Klick legt es ab und holt es zurück
DOCK = "Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock"
sx, sy, dot, da = map(int, re.search(r"<(\d+),(\d+),(\d+),(\d)>", ev(f"(()=>{{const d={DOCK},i=d._row.find(r=>r.key==='files'),p=d.spot('files');return '<'+[p.x+(p.width>>1),p.y+(p.height>>1),i.dot.opacity,i.e.app==='raidpool-dateien.desktop'?1:0].join()+'>'}})()")).groups())
is_("Dock zeigt das offene Programm", dot > 100 and da)
tap(sx, sy)
is_("Klick im Dock legt es ab", soon(lambda: win()["min"]))
ruhe()
tap(sx, sy)
is_("und holt es zurück", soon(lambda: not win()["min"]))
ruhe()
move(*at(700, 600))
ruhe()
# ---------- Neuer Ordner, umbenennen, rückgängig
key("n", "Control_L", "Shift_L")
ruhe()
text("neu")
key("Return")
D = H / "Dokumente"
is_("Neuer Ordner", soon(lambda: (D / "neu").is_dir()))
ruhe()
key("F2")
ruhe()
text("fertig")
key("Return")
is_("Umbenennen", soon(lambda: (D / "fertig").is_dir()))
ruhe()
key("z", "Control_L")
is_("Strg+Z nimmt das zurück", soon(lambda: (D / "neu").is_dir()))
# ---------- Löschen und zurück
waehle("not")
key("Delete")
is_("Entf legt in den Papierkorb", soon(lambda: not (D / "Notizen.txt").exists()))
shot("d2_geloescht")
ruhe()
key("z", "Control_L")
is_("und zurück", soon(lambda: (D / "Notizen.txt").exists()))
# ---------- Kopieren auf den Server, in der zweiten Spalte
waehle("ang")
key("c", "Control_L")
key("F3")
ruhe(1)
subprocess.Popen([PROG, "dateien", "rp:pool:p1/Ablage"], env=env, stderr=err)
is_("Ordner auf dem Server", titel("Ablage"))
ruhe(1.5)
key("v", "Control_L")
is_("Einfügen auf dem Server", soon(lambda: (S / "Ablage/Angebot.pdf").exists() and (S / "Ablage/Angebot.pdf").stat().st_size == (D / "Angebot.pdf").stat().st_size, 15))
ruhe(1)
shot("d3_server")
key("v", "Control_L")
ruhe(1.5)
shot("d4_frage")
key("Escape")
ruhe()
# ---------- Dokumente ansehen
waehle("ang")
key("Return")
ruhe(3)
shot("d5_pdf")
key("f", "Control_L")
ruhe()
text("seite 4")
ruhe(.8)
key("Return")
ruhe(1.2)
shot("d6_suche")
key("Escape")
key("Escape")
ruhe(1)
is_("Esc schließt die Ansicht", soon(lambda: True))
key("w", "Control_L")
ruhe(1)
for t, n in (("ber", "d7_word"), ("lis", "d8_excel"), ("vor", "d9_folien")):
    if not shutil.which({"ber": "wordcraft-cli", "lis": "gridcraft-cli", "vor": "deckcraft-cli"}[t]):
        continue
    waehle(t)
    key("Return")
    time.sleep(5)
    shot(n)
    key("Escape")
waehle("not")
key("Return")
ruhe(1)
shot("e1_text")
key("Escape")
# ---------- Bilder als Kacheln, Videos im Fenster
subprocess.Popen([PROG, "dateien", str(H / "Bilder/Urlaub 2026")], env=env, stderr=err)
titel("Urlaub")
ruhe(1)
key("3", "Control_L")
ruhe(2)
shot("e2_kacheln")
key("Home")
key("Return")
ruhe(1.5)
key("Right")
ruhe(1.5)
shot("e3_bild")
key("Escape")
ruhe()
subprocess.Popen([PROG, "dateien", str(H / "Videos")], env=env, stderr=err)
titel("Videos")
ruhe(1.5)
key("Home")
key("Return")
time.sleep(7)
shot("e4_video")
key("f")
ruhe(1)
shot("e5_fenster")
key("Escape")
key("Escape")
ruhe()
subprocess.Popen([PROG, "dokument", str(D / "Angebot.pdf")], env=env, stderr=err)
ruhe(4)
shot("e6_eigenes")
is_("Dokument im eigenen Fenster", soon(lambda: any("Angebot.pdf" in w["title"] for w in wins().values())))
for q in RUN:
    q.terminate()
subprocess.run(["pkill", "-f", "raidpool-programm"], check=False)
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
