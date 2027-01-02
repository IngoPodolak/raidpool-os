"""Der eigene Player in einer echten GNOME-Sitzung. Aufruf: PROG=<raidpool-programm> FILME=<Ordner mit „Folge 1.mkv“, „Folge 2.mp4“> CHECK=tests/player_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
PROG, DIR = os.environ["PROG"], Path(os.environ["FILME"])
ev("const C=imports.gi.Clutter; global._vk=C.get_default_backend().get_default_seat().create_virtual_device(C.InputDeviceType.KEYBOARD_DEVICE); 1")


def key(k, mod=None):
    for s, l in ((1, [mod, k]), (0, [k, mod])):
        for x in filter(None, l):
            ev(f"global._vk.notify_keyval(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.KEY_{x},{s});1")
    time.sleep(.5)


def film(): return next((w for w in wins().values() if "Player" in w["title"]), None)  # noqa: E704


env = {**os.environ, "QT_QPA_PLATFORM": "wayland", "RAIDPOOL_STUMM": "1", "RAIDPOOL_MESSEN": os.environ.get("MESSEN", "1")}
time.sleep(4)
err = open("/tmp/player.err", "w")
p = subprocess.Popen([PROG, "player", str(DIR / "Folge 1.mkv")], env=env, stderr=err)
is_("Video öffnet sich", soon(lambda: film() and "Folge 1" in film()["title"]))
time.sleep(3)
a = film()
move(a["x"] + 500, a["y"] + 300)
time.sleep(1.2)
shot("p1")
key("c")
shot("p2_untertitel")
key("f")
time.sleep(1.4)
b = film()
is_("F füllt den Platz über der Leiste", b["w"] > 1800 and b["h"] < 1120)
shot("p3_fenster")
key("Escape")
time.sleep(1.4)
is_("Esc geht einen Schritt zurück", abs(film()["w"] - a["w"]) < 5)
move(a["x"] + 500, a["y"] + 300)
click()
time.sleep(.08)
click()
time.sleep(1.2)
is_("Doppelklick füllt den Bildschirm", soon(lambda: film()["h"] == 1200, 12))
time.sleep(3.2)
shot("p4_bild")
key("Escape")
time.sleep(1.4)
print(film()["w"], film()["h"])
is_("und Esc zurück ins Fenster", abs(film()["w"] - a["w"]) < 5)
key("b")
time.sleep(1.5)
shot("p5_liste")
key("b")
a = film()
tap(a["x"] + a["w"] - 20 - (a["w"] - 40 - 940 if a["w"] > 980 else 0) / 2 - 16 - 21 - 88, a["y"] + a["h"] - 22 - 104 + 69)
time.sleep(1.5)
shot("p6_zahnrad")
key("Escape")
vor = film()["title"]   # je nach Tempo des Rechners läuft schon Folge 2
key("N", "Shift_L")
is_("Umschalt+N spielt die nächste Folge", soon(lambda: film()["title"] != vor, 12))
key("End")
time.sleep(1)
key("q")
is_("Q schließt", soon(lambda: p.poll() is not None))
p = subprocess.Popen([PROG, "player", str(DIR / "Folge 2.mp4")], env=env, stderr=err)
is_("Am Ende folgt das nächste Video", soon(lambda: film() and "Folge 10" in film()["title"], 30))
p.terminate()
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
