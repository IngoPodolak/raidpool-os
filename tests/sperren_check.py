"""Sperren, Entsperren und neue Bildschirme: Danach müssen Leiste und Startseite wieder dastehen. Netz und Ton sind echt.
Aufruf wie schnell_check.py (Root): CHECK=tests/sperren_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

Q = Path(__file__).with_name("schnell_check.py")
exec(Q.read_text().split("js(\"S.bt=true;")[0].replace("__file__", repr(str(Q))))  # noqa: S102
X = "Main.extensionManager.lookup('raidpool-shell@raidpool')"


def stand(): return ev(f"const Q={X}.stateObj;[{X}.state,!!Q._dock,Q._dock?._root.opacity,!!Q._start,Q._ready,Q._start?.get_compositor_private()?.opacity,Q._held].join()")  # noqa: E704


print(ev(f"const S={X}.stateObj._dock.sys;'Geräte '+(S.lan.c?.get_devices().length??-1)+' Ton '+S.ton.outs.length"))
print("vorher", stand())
for n in (1, 2):
    ev("Main.sessionMode.pushMode('unlock-dialog');1")
    time.sleep(2.5)
    ev("Main.sessionMode.popMode('unlock-dialog');1")
    time.sleep(6)
    print("nach Sperre", n, stand())
    is_(f"Oberfläche steht nach Sperre {n}", "1,true,255,true,true,255" in stand())
shot("nach_sperre")
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
