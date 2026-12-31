"""Größe der Anzeige gegen einen echten Mutter ohne Bildschirm. Aufruf: dbus-run-session python3 tests/screen_check.py"""
import os, subprocess, sys, time  # noqa: E401
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import screen  # noqa: E402


def gio():
    from gi.repository import Gio, GLib
    return Gio, GLib, None
os.environ["GSETTINGS_BACKEND"] = "dconf"
p = subprocess.Popen(["mutter", "--headless", "--wayland", "--no-x11", "--virtual-monitor", "3840x2160", "--virtual-monitor", "1920x1200"], stderr=subprocess.DEVNULL)
try:
    time.sleep(4)
    print(screen.show(gio))
    a, b = (x["id"] for x in screen.show(gio))
    for con, pct in ((a, 150), (b, 125), (a, 200), (a, 100)):
        screen.change(gio, con, pct)
        time.sleep(1.5)
        s = screen.state(gio)
        now = {x["id"]: x["now"] for x in screen.show(gio)}
        print(con, pct, now, [x[:3] for x in s[2]])
        assert abs(now[con] - pct) < 6
    try:
        screen.change(gio, a, 777)
        raise SystemExit("777 angenommen")
    except ValueError:
        print("ok")
finally:
    p.kill()
