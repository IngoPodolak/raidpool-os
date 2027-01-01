"""Ein Fenstersystem für alles: Programme und eigene Fenster in einer echten GNOME-Sitzung ohne Bildschirm.
Aufruf: tests/fenster_check.sh. Bewegt eine echte Maus und prüft, wo die Fenster danach stehen."""
import json
import os
import subprocess
import sys
import time

BAD = []


def call(path, method, *a):
    name = method.rsplit(".", 1)[0]
    return subprocess.run(["gdbus", "call", "--session", "-d", name, "-o", path, "-m", method, *a], capture_output=True, text=True).stdout.strip()


def ev(js): return call("/org/gnome/Shell", "org.gnome.Shell.Eval", js)  # noqa: E704
def move(x, y): ev(f"global._vp.notify_absolute_motion(imports.gi.GLib.get_monotonic_time(),{x},{y})")  # noqa: E704
def key(d): ev(f"global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.{'PRESSED' if d else 'RELEASED'})")  # noqa: E704
def wins(): return {w["title"]: w for w in json.loads(call("/org/raidpool/Shell", "org.raidpool.Shell.List")[2:-3])}  # noqa: E704


def drag(a, b, n=14):
    move(*a)
    time.sleep(.15)
    key(1)
    time.sleep(.1)
    for i in range(1, n + 1):
        move(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
        time.sleep(.03)
    time.sleep(.5)
    key(0)
    time.sleep(1.6)


def head(n):
    w = wins()[n]
    return max(5, w["x"]) + 200, w["y"] + 18


def twice(n):
    move(*head(n))
    for _ in range(2):
        key(1)
        time.sleep(.04)
        key(0)
        time.sleep(.06)
    time.sleep(1.8)


def at(n, x, y, w, h, t):
    r = wins()[n]
    ok = all(abs(r[k] - v) < 4 for k, v in zip("xywh", (x, y, w, h)))
    print("ok  " if ok else "FEHL", t, "" if ok else {k: round(r[k]) for k in "xywh"})
    if not ok:
        BAD.append(t)


def picked(x, y): return ev(f"let a=global.stage.get_actor_at_pos(imports.gi.Clutter.PickMode.REACTIVE,{x},{y}); while(a&&!a.meta_window)a=a.get_parent(); a?a.meta_window.get_title():'nichts'")  # noqa: E704


def is_(t, v):
    print("ok  " if v else "FEHL", t)
    if not v:
        BAD.append(t)


ev("const C=imports.gi.Clutter; global._vp=C.get_default_backend().get_default_seat().create_virtual_device(C.InputDeviceType.POINTER_DEVICE); 1")
APP = """import gi,sys; gi.require_version("Gtk","3.0"); from gi.repository import Gtk,GLib
GLib.set_prgname(sys.argv[1]); w=Gtk.Window(title=sys.argv[1]); w.set_default_size(900,600); w.set_titlebar(Gtk.HeaderBar(title=sys.argv[1],show_close_button=True)); w.add(Gtk.Label(label=sys.argv[1])); w.connect("destroy",Gtk.main_quit); w.show_all(); Gtk.main()"""
for n in ("Eins", "Zwei"):
    subprocess.Popen([sys.executable, "-c", APP, n], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(2)
drag(head("Zwei"), (740, 45))
at("Zwei", 965, 10, 945, 1078, "Programm über die Auswahl oben angedockt")
at("Eins", 10, 10, 945, 1078, "das andere rückt in den freien Platz")
w = wins()["Eins"]
drag((w["x"] + w["w"] + 2, w["y"] + 400), (1200, 600))
at("Zwei", 1208, 10, 702, 1078, "Nachbar geht beim Ziehen der Kante mit")
drag(head("Eins"), (1000, 400))
is_("losgezogen schwebt es wieder in alter Größe", abs(wins()["Eins"]["w"] - 900) < 4)
twice("Eins")
at("Eins", 10, 10, 1900, 1078, "Doppelklick macht groß, die Leiste bleibt frei")
twice("Eins")
is_("noch einmal zurück", abs(wins()["Eins"]["w"] - 900) < 4)
# Einstellungen gibt es noch als Fenster der Startseite, die übrigen großen Bereiche sind eigene Programme
subprocess.run(["gdbus", "call", "--session", "--dest", "org.raidpool.Shell", "--object-path", "/org/raidpool/Shell", "--method", "org.raidpool.Shell.Open", '{"key": "settings"}'], check=False, stdout=subprocess.DEVNULL)
time.sleep(5)
is_("eigenes Fenster liegt vor dem Programm", "\"Eins\"" not in picked(1000, 500))
drag((1000, 40), (1300, 420), 20)
w = wins()["Eins"]
spots = [(w["x"] + dx, w["y"] + dy) for dx in (30, 450, w["w"] - 30) for dy in (60, 300, w["h"] - 30)]
got = ["\"Eins\"" in picked(int(x), int(y)) for x, y in spots]
is_(f"daneben bleibt das Programm greifbar {got.count(True)}/9", 0 < got.count(True) < 9)
if os.environ.get("BILD"):
    call("/org/gnome/Shell/Screenshot", "org.gnome.Shell.Screenshot.Screenshot", "false", "false", os.environ["BILD"].replace(".", "_1."))
call("/org/raidpool/Shell", "org.raidpool.Shell.Activate", str(wins()["Eins"]["id"]))
time.sleep(1)
twice("Eins")   # groß: reicht jetzt bis kurz über die Leiste
x0 = 700
move(x0, 1140)
time.sleep(.3)
for i in range(30):   # langsam über die Leiste
    move(x0 + i * 2, 1140)
    time.sleep(.02)
time.sleep(1)
if os.environ.get("BILD"):
    call("/org/gnome/Shell/Screenshot", "org.gnome.Shell.Screenshot.Screenshot", "false", "false", os.environ["BILD"])
low = wins()["Eins"]["y"] + wins()["Eins"]["h"]
is_("vergrößertes Symbol steht vor dem Programm", any("\"Eins\"" not in picked(x, int(low) - 3) for x in range(x0 - 40, x0 + 160, 8)))
move(900, 500)
time.sleep(1.5)
is_("danach ist es wieder ganz", all("\"Eins\"" in picked(x, int(low) - 3) for x in range(500, 1400, 20)))
sys.exit(1 if BAD else 0)
