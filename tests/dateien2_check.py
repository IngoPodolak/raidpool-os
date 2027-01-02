"""Dateimanager, zweiter Teil: Ansichten, Durchblättern mit Filmstreifen und Diashow, Ziehen mit Nachfrage, Übertragungen. Aufruf wie dateien_check.py"""
import os
from pathlib import Path

os.environ["LANGSAM"] = "1"

exec(Path(__file__).with_name("dateien_check.py").read_text().split("dbl(*row(0))")[0])  # noqa: S102


def titel(t, n=12): return soon(lambda: (win() or {}).get("title", "").startswith(t), n)  # noqa: E704


def geh(o, t):
    subprocess.Popen([PROG, "dateien", o], env=env, stderr=err)
    r = titel(t)
    time.sleep(1.6)
    return r


def zieh(a, b, *mods):
    """Von a nach b ziehen, in kleinen Schritten wie mit der Hand."""
    (x0, y0), (x1, y1) = at(*a), at(*b)
    move(x0, y0)
    time.sleep(.3)
    ev("global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.PRESSED);1")
    for i in range(1, 9):   # erst vom Fleck, dann die Taste, dann aufs Ziel. Wer dort zu lange wartet, öffnet den Ordner
        move(x0 + 40 + i * 4, y0 + 200)
        time.sleep(.02)
    for m in mods:
        ev(f"global._vk.notify_keyval(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.KEY_{m},1);1")
    time.sleep(.2)
    move(x1, y1)
    time.sleep(.1)
    move(x1 + 2, y1)
    time.sleep(.2)
    ev("global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.RELEASED);1")
    for m in mods:
        ev(f"global._vk.notify_keyval(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.KEY_{m},0);1")
    time.sleep(.9)


# ---------- Ansichten
B = H / "Bilder/Urlaub 2026"
shutil.copy(next(Path(os.environ["FILME"]).glob("Folge*.mp4")), B / "DJI_0099.MP4")
(B / "Auswahl").mkdir()
is_("Bilder", geh(str(B), "Urlaub"))
for n, k in enumerate(("details", "liste", "kacheln", "spalten", "fotos", "medien"), 1):
    key(str(n), "Control_L")
    time.sleep(1.5)
    shot("z1_" + k)
key("3", "Control_L")
time.sleep(1)
# Menü „Ansicht“
tap(*at(win()["w"] - 22 - 38 * 2 - 12 - 50, 74 + 19))
time.sleep(.8)
shot("z2_wahl")
key("Escape")
time.sleep(.4)
# ---------- Durchblättern
key("Home")
key("Right")
key("Return")
time.sleep(2)
shot("z3_bild")
key("Right")
time.sleep(1)
move(*at(900, 400))
for _ in range(4):
    ev("global._vp.notify_discrete_scroll(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.ScrollDirection.UP,imports.gi.Clutter.ScrollSource.WHEEL);1")
    time.sleep(.1)
time.sleep(.6)
shot("z4_zoom")
key("0")
key("space")
time.sleep(1)
shot("z5_dia")
time.sleep(5)
shot("z5_dia2")
key("space")
key("End")
time.sleep(4)
shot("z6_video")
key("q")
time.sleep(.6)
shot("z7_ohne")
key("q")
key("Escape")
time.sleep(.6)
# ---------- Ziehen mit Nachfrage
key("1", "Control_L")
time.sleep(1)
zieh(row(1), row(0))
shot("z8_frage")
is_("Ziehen fragt erst", not list((B / "Auswahl").iterdir()))
ms = at(*row(0))
tap(ms[0] + 60, ms[1] + 8 + 28 + 19)
is_("Kopieren aus der Frage", soon(lambda: len(list((B / "Auswahl").iterdir())) == 1))
time.sleep(1)
zieh(row(2), row(0), "Shift_L")
shot("z9_shift")
is_("Umschalt verschiebt gleich", soon(lambda: len(list((B / "Auswahl").iterdir())) == 2 and len(list(B.glob("*.JPG"))) == 8))
zieh(row(3), row(0), "Control_L")
is_("Strg kopiert gleich", soon(lambda: len(list((B / "Auswahl").iterdir())) == 3 and len(list(B.glob("*.JPG"))) == 8))
# ---------- Übertragungen: viele Dateien auf den Server, der sich Zeit lässt
V = H / "Dokumente/Sammlung"
V.mkdir()
for i in range(40):
    (V / f"DJI_{i:04}.MP4").write_bytes(os.urandom(1 << 20) * 6)
is_("Dokumente", geh(str(H / "Dokumente"), "Dokumente"))
text("sam")
time.sleep(.4)
key("c", "Control_L")
is_("Server", geh("rp:pool:p1/Ablage", "Ablage"))
key("v", "Control_L")
time.sleep(2.2)
shot("za_laeuft")
W = win()["w"]
tap(*at(W - 22 - 240, win()["h"] - 300))
time.sleep(1.5)
shot("zb_dateien")
is_("Alles angekommen", soon(lambda: len(list((S / "Ablage/Sammlung").glob("*.MP4"))) == 40, 60))
time.sleep(2)
shot("zc_fertig")
is_("Kein Absturz", p.poll() is None)
for q in RUN:
    q.terminate()
subprocess.run(["pkill", "-f", "raidpool-programm"], check=False)
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
