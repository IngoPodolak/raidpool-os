"""Größe der Anzeige je Bildschirm. GNOME nennt die möglichen Stufen und fragt nach dem Ändern, ob es so bleiben soll."""
import time

NAME, PATH = "org.gnome.Mutter.DisplayConfig", "/org/gnome/Mutter/DisplayConfig"
FINE = "scale-monitor-framebuffer"   # erlaubt Zwischenstufen wie 125 %
STEPS = (1, 1.25, 1.5, 1.75, 2, 2.25, 2.5, 3)


def call(gio, method, arg=None):
    Gio, _, _ = gio()
    return Gio.bus_get_sync(Gio.BusType.SESSION, None).call_sync(NAME, PATH, NAME, method, arg, None, Gio.DBusCallFlags.NONE, 8000, None)


def state(gio):
    serial, mons, logical, props = call(gio, "GetCurrentState").unpack()
    out = {}
    for (con, *_), modes, p in mons:
        if m := next((m for m in modes if m[6].get("is-current")), None):
            out[con] = {"id": con, "n": p.get("display-name") or con, "inside": bool(p.get("is-builtin")), "mode": m[0], "w": m[1], "h": m[2], "scales": m[5]}
    return serial, out, logical, props


def steps(m, fine=True):
    """Glatte Stufen, zu denen der Bildschirm eine passende anbietet. Unter 800 × 500 Punkten bleibt zu wenig Platz.
    Zwischenstufen nennt GNOME erst, wenn sie eingeschaltet sind. Das passiert beim ersten Ändern."""
    m = m if fine else {**m, "scales": STEPS}
    l = {}
    for s in STEPS:
        near = min(m["scales"], key=lambda x: abs(x - s), default=None)
        if near and abs(near - s) < .06 and max(m["w"], m["h"]) / near >= 800 and min(m["w"], m["h"]) / near >= 500:
            l[round(s * 100)] = near
    return l


def show(gio):
    Gio, _, _ = gio()
    fine = FINE in Gio.Settings.new("org.gnome.mutter").get_strv("experimental-features")
    _, mons, logical, _ = state(gio)
    now = {m[0]: x[2] for x in logical for m in x[5]}
    return [{"id": k, "n": m["n"], "inside": m["inside"], "now": round(now[k] * 100), "steps": list(steps(m, fine))} for k, m in mons.items() if k in now]


def place(logical, size):
    """Bildschirme nach dem Ändern wieder lückenlos nebeneinander oder übereinander stellen."""
    side = len({x[0] for x in logical}) > 1
    out, at = [], 0
    for x in sorted(logical, key=lambda x: (x[0], x[1]) if side else (x[1], x[0])):
        w, h = size(x)
        out.append(((at, 0) if side else (0, at)) + tuple(x[2:]))
        at += w if side else h
    return out


def change(gio, con, pct):
    Gio, GLib, _ = gio()
    g = Gio.Settings.new("org.gnome.mutter")
    if FINE not in (l := g.get_strv("experimental-features")):
        g.set_strv("experimental-features", [*l, FINE])
        Gio.Settings.sync()
        time.sleep(1.5)
    serial, mons, logical, props = state(gio)
    if con not in mons or pct not in (st := steps(mons[con])):
        raise ValueError("Diese Größe kann der Bildschirm nicht")
    new = [(x[0], x[1], st[pct] if any(m[0] == con for m in x[5]) else x[2], *x[3:]) for x in logical]

    def size(x):
        m = mons[x[5][0][0]]
        w, h = (m["h"], m["w"]) if x[3] % 2 else (m["w"], m["h"])
        return (w, h) if props.get("layout-mode") == 2 else (round(w / x[2]), round(h / x[2]))
    l = [(x, y, s, t, main, [(m[0], mons[m[0]]["mode"], {}) for m in ms]) for x, y, s, t, main, ms, *_ in place(new, size)]
    call(gio, "ApplyMonitorsConfig", GLib.Variant("(uua(iiduba(ssa{sv}))a{sv})", (serial, 2, l, {})))
