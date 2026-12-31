"""Schalter im Statusfenster: Bluetooth, Helligkeit, Nachtlicht, Ruhe und Energie. Was es auf dem Gerät nicht gibt, fehlt in der Antwort."""
import asyncio
import re

GS = {"night": ("org.gnome.settings-daemon.plugins.color", "night-light-enabled", "true", "false"), "quiet": ("org.gnome.desktop.notifications", "show-banners", "false", "true")}
LIGHT = ["gdbus", "call", "--session", "-d", "org.gnome.SettingsDaemon.Power", "-o", "/org/gnome/SettingsDaemon/Power"]
FACE = "org.gnome.SettingsDaemon.Power.Screen"
MODES = {"power-saver": "Sparsam", "balanced": "Ausgewogen", "performance": "Leistung"}


async def sh(*cmd, timeout=6):
    try:
        p = await asyncio.create_subprocess_exec(*cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
        return p.returncode, (await asyncio.wait_for(p.communicate(), timeout))[0].decode(errors="replace").strip()
    except (OSError, asyncio.TimeoutError):
        return 1, ""


async def state():
    (b0, bt), (l0, li), (p0, mode), *g = await asyncio.gather(sh("rfkill", "-n", "-o", "TYPE,SOFT"), sh(*LIGHT, "-m", "org.freedesktop.DBus.Properties.Get", FACE, "Brightness"), sh("powerprofilesctl", "get"),
                                                              *[sh("gsettings", "get", s, k) for s, k, *_ in GS.values()])
    out = {}
    if m := re.search(r"^bluetooth\s+(\w+)", bt, re.M):
        out["bt"] = m[1] == "unblocked"
        out["btn"] = (await sh("bluetoothctl", "devices", "Connected"))[1].split(" ", 2)[-1].split("\n")[0] if out["bt"] else ""
    if m := re.search(r"<(-?\d+)>", li):
        if int(m[1]) >= 0:
            out["light"] = int(m[1])
    if not p0 and mode in MODES:
        out["mode"], out["modeName"] = mode, MODES[mode]
    for (k, v), (c, t) in zip(GS.items(), g):
        if not c:
            out[k] = t == v[2]
    return out


async def change(d):
    k, v = d["k"], d.get("v")
    if k == "bt":
        r = await sh("rfkill", "unblock" if v else "block", "bluetooth")
    elif k == "light":
        r = await sh(*LIGHT, "-m", "org.freedesktop.DBus.Properties.Set", FACE, "Brightness", f"<int32 {max(4, min(100, int(v)))}>")
    elif k == "mode":
        l = list(MODES)
        r = await sh("powerprofilesctl", "set", l[(l.index(v) + 1) % 3])
        if r[0]:   # nicht jedes Gerät kennt „Leistung“
            r = await sh("powerprofilesctl", "set", l[0])
    elif k in GS:
        s, n, on, off = GS[k]
        r = await sh("gsettings", "set", s, n, on if v else off)
    else:
        raise ValueError("Unbekannter Schalter")
    if r[0]:
        raise ValueError("Das ließ sich nicht umschalten")
