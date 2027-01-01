"""Zweiter, breiter Bildschirm kommt dazu und der eingebaute geht aus, wie am Dock mit zugeklapptem Gerät.
Aufruf: ZWEI=5120x1440 CHECK=tests/monitor_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
Gio = __import__("gi.repository.Gio", fromlist=["x"])
GLib = __import__("gi.repository.GLib", fromlist=["x"])
bus = Gio.bus_get_sync(Gio.BusType.SESSION)


def dc(m, a=None): return bus.call_sync("org.gnome.Mutter.DisplayConfig", "/org/gnome/Mutter/DisplayConfig", "org.gnome.Mutter.DisplayConfig", m, a, None, 0, 9000, None)  # noqa: E704


def nur(*which):   # [(Nummer, Haupt)]
    serial, mons = dc("GetCurrentState").unpack()[:2]
    mons = sorted(mons, key=lambda m: m[1][0][1])
    out, x = [], 0
    for i, first in which:
        out.append((x, 0, 1.0, 0, first, [(mons[i][0][0], mons[i][1][0][0], {})]))
        x += mons[i][1][0][1]
    dc("ApplyMonitorsConfig", GLib.Variant("(uua(iiduba(ssa{sv}))a{sv})", (serial, 1, out, {})))


def stand(): return ev("const Q=Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj,m=Main.layoutManager.primaryMonitor,f=Q._start?.get_frame_rect();[m.x,m.y,m.width,m.height].join(' ')+'|'+[f?.x,f?.y,f?.width,f?.height].join(' ')+'|'+Q._dock._root.opacity+'|'+Q._start?.get_compositor_private()?.opacity")  # noqa: E704


def steht(n, t):
    time.sleep(5)
    s = stand()
    a = s.split('"')[1].split("|")
    print(n, s)
    is_(t, a[0] == a[1] and a[2:] == ["255", "255"])
    shot(n)


nur((0, True))
steht("m1_laptop", "Nur der Laptop")
nur((0, True), (1, False))
steht("m2_dazu", "Breiter Monitor kommt dazu")
nur((1, True))
steht("m3_zu", "Deckel zu, nur der breite Monitor")
nur((0, False), (1, True))
steht("m4_auf", "Deckel auf, breiter Monitor bleibt Hauptbildschirm")
# ---------- Ein angeschlossener Monitor hat Vorrang, von selbst
name = sorted(dc("GetCurrentState").unpack()[1], key=lambda m: m[1][0][1])[0][0][0]
nur((0, True))
time.sleep(2)
ev(f"Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._pretend={json.dumps(name)};1")
nur((0, True), (1, False))
steht("m5_vorrang", "Monitor angesteckt, Oberfläche steht")
is_("und er ist der Hauptbildschirm", "5120 1440|" in stand())
nur((0, True), (1, False))
time.sleep(3)
is_("Wer danach anders wählt, behält das", "1920 1200|" in stand())
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
