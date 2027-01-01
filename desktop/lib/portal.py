#!/usr/bin/env python3
"""Öffnen- und Speichern-Dialog für alle Programme: der RAIDPool-Dateimanager statt der verschiedenen Dialoge.
Programme fragen dafür das Portal des Systems (xdg-desktop-portal), das reicht die Frage hierher weiter. Klappt das eigene Fenster
nicht, antwortet der Dialog von GTK. Niemand steht dadurch ohne Dialog da."""
import fnmatch
import json
import os
import signal
import sys
import time
from pathlib import Path

from gi.repository import Gio, GLib

NAME, PFAD, IFACE = "org.freedesktop.impl.portal.desktop.raidpool", "/org/freedesktop/portal/desktop", "org.freedesktop.impl.portal.FileChooser"
GTK = "org.freedesktop.impl.portal.desktop.gtk"
PROG = os.environ.get("RAIDPOOL_PROGRAMM", "/usr/lib/raidpool-os/raidpool-programm")
ART = {"OpenFile": "oeffnen", "SaveFile": "speichern", "SaveFiles": "ordner"}
SIG = "(ossssa{sv})"   # Griff, Programm, Fenster, Titel, Angaben
XML = f"""<node><interface name="{IFACE}">{"".join(f'''<method name="{m}"><arg type="o" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="a{{sv}}" direction="in"/>
<arg type="u" direction="out"/><arg type="a{{sv}}" direction="out"/></method>''' for m in ART)}<property name="version" type="u" access="read"/></interface>
<interface name="org.freedesktop.impl.portal.Request"><method name="Close"/></interface></node>"""
ENDE = []


def endungen():
    """Zu jedem Dateityp seine Endungen, wie das System sie kennt."""
    d = {}
    for f in (Path("/usr/share/mime/globs2"), Path.home() / ".local/share/mime/globs2"):
        try:
            for z in f.read_text(errors="replace").splitlines():
                t = z.split(":")
                if not z.startswith("#") and len(t) >= 3 and t[2].startswith("*."):
                    d.setdefault(t[1], []).append(t[2])
        except OSError:
            continue
    return d


def muster(regeln, typen):
    l = []
    for art, was in regeln:
        if art == 0:
            l.append(was)
        elif was in ("*/*", "application/octet-stream"):
            l.append("*")
        else:
            l += [g for t, gs in typen.items() if fnmatch.fnmatchcase(t, was) for g in gs]
    l = list(dict.fromkeys(l))
    return ["*"] if "*" in l or not l else l


def text(b):
    return bytes(b).split(b"\0")[0].decode(errors="surrogateescape") if b else ""


def name_von(app):
    """„für Google Chrome“ im Kopf des Dialogs."""
    try:
        return Gio.DesktopAppInfo.new(app + ".desktop").get_display_name() if app else ""
    except TypeError:
        return ""


def auftrag(art, app, eltern, titel, o):
    typen, filt = endungen() if o.get("filters") or o.get("current_filter") else {}, list(o.get("filters") or [])
    jetzt = o.get("current_filter")
    if jetzt and jetzt not in filt:
        filt.insert(0, jetzt)
    ordner = art == "ordner" or bool(o.get("directory"))
    d = {"art": "ordner" if ordner else art, "eltern": eltern, "app": app, "von": name_von(app), "mehrere": bool(o.get("multiple")), "ja": (o.get("accept_label") or "").replace("_", ""),
         "titel": titel or ("Ordner wählen" if ordner else "Speichern unter" if art == "speichern" else "Datei öffnen"), "name": o.get("current_name") or "",
         "pfad": text(o.get("current_folder")), "filter": [{"name": n, "muster": muster(r, typen)} for n, r in filt], "filterNr": filt.index(jetzt) if jetzt else 0,
         "wahlen": [{"id": i, "name": n, "liste": [list(x) for x in l], "jetzt": v or (l[0][0] if l else "false")} for i, n, l, v in o.get("choices") or []]}
    if alt := text(o.get("current_file")):
        d["pfad"], d["name"] = os.path.dirname(alt), os.path.basename(alt)
    return d, filt


def ergebnis(r, art, filt, o):
    uris = [Path(p).as_uri() for p in r["pfade"]]
    if art == "ordner" and "files" in o:   # mehrere Dateien auf einmal speichern: derselbe Ordner für alle, nichts wird überschrieben
        dort, uris, da = Path(r["pfade"][0]), [], set()
        for b in o["files"]:
            n = Path(text(b)).name or "Datei"
            f, i = dort / n, 1
            while f.exists() or f in da:
                f, i = dort / f"{Path(n).stem} ({i}){Path(n).suffix}", i + 1
            da.add(f)
            uris.append(f.as_uri())
    d = {"uris": GLib.Variant("as", uris), "writable": GLib.Variant("b", True)}
    if filt:
        d["current_filter"] = GLib.Variant("(sa(us))", filt[r.get("filterNr", 0)])
    if o.get("choices"):
        d["choices"] = GLib.Variant("a(ss)", [(k, str(v)) for k, v in (r.get("wahlen") or {}).items()])
    return d


def rufe(con, _s, _p, _i, methode, args, inv):
    griff, app, eltern, titel, o = args.unpack()
    art, stand = ART[methode], {"weg": False, "ab": time.monotonic()}
    d, filt = auftrag(art, app, eltern, titel, o)
    ENDE.append(griff)

    def zu():
        if griff in ENDE:
            ENDE.remove(griff)
            con.unregister_object(stand["reg"])

    def antworte(code, erg=None):
        zu()
        inv.return_value(GLib.Variant("(ua{sv})", (code, erg or {})))

    def reserve():
        """Der Dialog von GTK bekommt dieselbe Frage."""
        def da(c, r):
            try:
                v = c.call_finish(r)
                zu()
                inv.return_value(v)
            except GLib.Error as x:
                print("Auch der Dialog von GTK antwortet nicht:", x.message, file=sys.stderr, flush=True)
                antworte(2)
        con.call(GTK, PFAD, IFACE, methode, args, GLib.VariantType("(ua{sv})"), Gio.DBusCallFlags.NONE, GLib.MAXINT, None, da)

    def fertig(p, r):
        try:
            _, aus, _ = p.communicate_utf8_finish(r)
        except GLib.Error:
            aus = ""
        if stand["weg"]:
            return antworte(2)
        try:
            a = json.loads((aus or "").strip().splitlines()[-1])
        except (ValueError, IndexError):
            print("Der eigene Dialog ist ausgefallen", file=sys.stderr, flush=True)
            return reserve()
        try:
            return antworte(0, ergebnis(a, art, filt, o)) if a.get("pfade") else antworte(1)
        except Exception as x:
            print("Dateidialog:", repr(x), file=sys.stderr, flush=True)
            return antworte(2)

    def schliesse(_c, _s2, _p2, _i2, _m, _a, inv2):
        stand["weg"] = True
        if stand.get("p"):
            stand["p"].send_signal(signal.SIGTERM)   # nie hart beenden, das nimmt in mutter 46 die Sitzung mit
        inv2.return_value(None)
    stand["reg"] = con.register_object(griff, KNOTEN.lookup_interface("org.freedesktop.impl.portal.Request"), schliesse, None, None)
    try:
        l = Gio.SubprocessLauncher.new(Gio.SubprocessFlags.STDOUT_PIPE)
        l.setenv("RAIDPOOL_WAHL", json.dumps(d), True)
        l.setenv("QT_QPA_PLATFORM", os.environ.get("QT_QPA_PLATFORM", "wayland;xcb"), True)
        stand["p"] = p = l.spawnv([PROG, "wahl"])
        p.communicate_utf8_async(None, None, fertig)
    except GLib.Error:
        reserve()


def ruhe():
    """Ohne offenen Dialog beendet sich der Dienst nach einer Weile, die nächste Frage startet ihn wieder."""
    if not ENDE and time.monotonic() - ruhe.zuletzt > 600:
        schleife.quit()
    if ENDE:
        ruhe.zuletzt = time.monotonic()
    return True


if __name__ == "__main__":
    KNOTEN = Gio.DBusNodeInfo.new_for_xml(XML)
    schleife = GLib.MainLoop()
    ruhe.zuletzt = time.monotonic()
    Gio.bus_own_name(Gio.BusType.SESSION, NAME, Gio.BusNameOwnerFlags.NONE, lambda c, _n: c.register_object(PFAD, KNOTEN.lookup_interface(IFACE), rufe, lambda *_: GLib.Variant("u", 4), None), None, lambda *_: schleife.quit())
    GLib.timeout_add_seconds(60, ruhe)
    schleife.run()
