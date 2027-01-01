"""Öffnen- und Speichern-Dialog für andere Programme: über das Portal, aus einem GTK-3-Programm und aus Chrome.
Aufruf wie maus_check.py. Braucht xdg-desktop-portal. Bilder landen in BILD."""
from pathlib import Path

_t = Path(__file__).with_name("maus_check.py").read_text()
exec(_t[:_t.index("PROBE = Path")] + _t[_t.index("PROBE = Path"):_t.index("def zieh(")])  # noqa: S102
p.kill()
time.sleep(.5)

T = Path(os.environ["HOME"])
os.environ["XDG_CURRENT_DESKTOP"] = env["XDG_CURRENT_DESKTOP"] = "raidpool:GNOME"
P = T / "portale"
P.mkdir()
(P / "raidpool.portal").write_text("[portal]\nDBusName=org.freedesktop.impl.portal.desktop.raidpool\nInterfaces=org.freedesktop.impl.portal.FileChooser;\nUseIn=raidpool\n")
(P / "raidpool-portals.conf").write_text("[preferred]\ndefault=none\norg.freedesktop.impl.portal.FileChooser=raidpool\n")
penv = {**env, "RAIDPOOL_PROGRAMM": PROG, "RAIDPOOL_PROBE": str(PROBE), "XDG_DESKTOP_PORTAL_DIR": str(P)}
RUN.append(subprocess.Popen(["python3.12", str(R.parent / "desktop/lib/portal.py")], env=penv, stderr=open("/tmp/portal.err", "w")))
time.sleep(1)
RUN.append(subprocess.Popen(["/usr/libexec/xdg-desktop-portal", "-r", "-v"], env=penv, stderr=open("/tmp/xdp.err", "w"), stdout=subprocess.DEVNULL))
time.sleep(5)
RUFER = T / "rufer.py"
RUFER.write_text('''import sys
from gi.repository import Gio, GLib
c = Gio.bus_get_sync(Gio.BusType.SESSION); m, o = sys.argv[1], eval(sys.argv[2], {"V": GLib.Variant})
l = GLib.MainLoop()
c.signal_subscribe("org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request", "Response", None, None, 0, lambda *a: (print(a[5].unpack(), flush=True), l.quit()))
c.call_sync("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop", "org.freedesktop.portal.FileChooser", m, GLib.Variant("(ssa{sv})", ("", sys.argv[3], o)), None, 0, -1, None)
l.run()
''')


def frag(methode, angaben, titel=""):
    return subprocess.Popen(["python3.12", str(RUFER), methode, angaben, titel], env=env, stdout=subprocess.PIPE, text=True)


def da(t): return soon(lambda: any(t in w["title"] for w in wins().values()), 8)  # noqa: E704


def aus(p):
    try:
        return p.communicate(timeout=10)[0].strip()
    except subprocess.TimeoutExpired:
        p.kill()
        return "keine Antwort"


D = H / "Dokumente"
(D / "Bild.png").write_bytes(b"x")
p = frag("OpenFile", f"{{'current_folder': V('ay', b'{D}\\0'), 'filters': V('a(sa(us))', [('Textdateien', [(1, 'text/plain')]), ('Alle Dateien', [(0, '*')])])}}", "Datei hochladen")
is_("Dialog geht auf", da("Datei hochladen"))
time.sleep(2)
shot("o1_oeffnen")
is_("Filter: nur Text", q("(() => { const l = []; for (let i = 0; i < feld.o.anzahl; i++) { const d = feld.o.nimm(i); if (!d.ordner) l.push(d.name); } return l.join(); })()") == "Notizen.txt")
q("filterNr = 1")
time.sleep(.4)
is_("Alle Dateien zeigt mehr", "Bild.png" in q("(() => { const l = []; for (let i = 0; i < feld.o.anzahl; i++) l.push(feld.o.nimm(i).name); return l.join(); })()"))
is_("Ohne Auswahl geht Öffnen nicht", q("kann") == "false")
q("feld.o.waehle(feld.o.finde('Notizen'))")
is_("Mit Auswahl schon", q("kann") == "true")
key("Return")
r = aus(p)
is_("Programm bekommt die Datei", f"file://{D}/Notizen.txt" in r and r.startswith("(0,") and "'Alle Dateien'" in r)

p = frag("OpenFile", "{'multiple': V('b', True)}")
da("Datei öffnen")
time.sleep(1.5)
is_("Merkt sich den letzten Ordner", q("feld.o.pfad") == "" and q("feld.name") == "Dokumente")
key("Escape")
is_("Esc bricht ab", aus(p).startswith("(1,"))

p = frag("SaveFile", f"{{'current_folder': V('ay', b'{D}\\0'), 'current_name': V('s', 'Notizen.txt'), 'choices': V('a(ssa(ss)s)', [('klein', 'Verkleinern', [], 'false'), ('art', 'Zeichensatz', [('u', 'UTF-8'), ('l', 'Latin 1')], 'u')])}}", "Speichern unter")
da("Speichern unter")
time.sleep(2)
shot("o2_speichern")
key("Return")
time.sleep(.8)
shot("o3_ersetzen")
is_("Fragt vor dem Ersetzen", q("frage.visible") == "true")
q("frage.weg()")
q("(() => { nf.text = 'Neu.txt'; wahlen = {klein: 'true', art: 'l'}; bestaetige(); })()")
r = aus(p)
is_("Neuer Name samt Zusatzwahl", "/Dokumente/Neu.txt" in r and "('klein', 'true')" in r and "('art', 'l')" in r)

p = frag("SaveFile", "{'current_name': V('s', 'Bericht'), 'filters': V('a(sa(us))', [('PDF', [(0, '*.pdf')])])}")
time.sleep(3)
q("bestaetige()")
is_("Hängt die Endung an", "Bericht.pdf" in aus(p))

p = frag("OpenFile", f"{{'directory': V('b', True), 'current_folder': V('ay', b'{D}\\0')}}")
da("Ordner wählen")
time.sleep(1.5)
q("bestaetige()")
is_("Ordner wählen", f"file://{D}'" in aus(p))

q_ = frag("OpenFile", "{}")
da("Datei öffnen")
time.sleep(1.5)
q("feld.geh('pool:p1', 'Medien/Filme')")
time.sleep(1.5)
q("(() => { for (let i = 0; i < feld.o.anzahl; i++) if (!feld.o.nimm(i).ordner) return feld.o.waehle(i); })()")
q("bestaetige()")
r = aus(q_)
f = r.split("file://")[-1].split("'")[0]
from urllib.parse import unquote  # noqa: E402
is_("Datei vom Server liegt danach auf dem Laptop", r.startswith("(0,") and os.path.getsize(unquote(f)) > 1000)

q_ = frag("SaveFile", "{'current_name': V('s', 'Vom Laptop.txt')}")
time.sleep(3)
q("feld.geh('pool:p1', 'Ablage')")
time.sleep(1.5)
q("bestaetige()")
f = Path(unquote(aus(q_).split("file://")[-1].split("'")[0]))
f.write_text("gespeichert")
is_("Auf den Server speichern", soon(lambda: (S / "Ablage/Vom Laptop.txt").exists() and (S / "Ablage/Vom Laptop.txt").read_text() == "gespeichert", 12))

G = T / "g3.py"
G.write_text('''import gi; gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, GLib
w = Gtk.Window(title="Fremdes Programm", default_width=900, default_height=600); w.show_all()
def los():
    d = Gtk.FileChooserNative.new("Bild einfügen", w, Gtk.FileChooserAction.OPEN, None, None)
    print(d.run(), d.get_filename(), flush=True); Gtk.main_quit()
GLib.timeout_add(1500, los); Gtk.main()
''')
p = subprocess.Popen(["python3.12", str(G)], env={**env, "GTK_MODULES": "raidpool-dialog"}, stdout=subprocess.PIPE, text=True)
is_("GTK 3 zeigt denselben Dialog", da("Bild einfügen"))
time.sleep(1.5)
shot("o4_gtk")
is_("und er gehört zu dessen Fenster", "Fremdes Programm" in ev("global.get_window_actors().map(a=>a.meta_window).find(w=>/Bild einf/.test(w.title))?.get_transient_for()?.title ?? 'nichts'"))
q("(() => { feld.o.waehle(0); while (feld.o.nimm(feld.o.zeiger).ordner) feld.o.waehle(feld.o.zeiger + 1); bestaetige(); })()")
is_("GTK 3 bekommt die Datei", aus(p).startswith("-3 /"))
# Ein Dialog, der zu einem Fenster gehört, muss sich lösen, bevor er verschwindet. Sonst stürzt mutter ab und mit ihm die Sitzung
for k in range(8):
    p = subprocess.Popen(["python3.12", str(G)], env={**env, "GTK_MODULES": "raidpool-dialog"}, stdout=subprocess.PIPE, text=True)
    da("Bild einfügen")
    time.sleep(.8)
    if k % 4 == 3:
        subprocess.run(["pkill", "-TERM", "-f", "raidpool-programm wahl"], check=False)
    else:
        [lambda: key("Escape"), lambda: q("close()"), lambda: ev("global.get_window_actors().map(a=>a.meta_window).find(w=>/Bild einf/.test(w.title))?.delete(global.get_current_time()); 1")][k % 4]()
    aus(p)
    time.sleep(.3)
is_("Die Sitzung übersteht viele Dialoge", isinstance(wins(), dict))
C = T / "c.html"
C.write_text("<title>Hochladen</title><input type=file id=f style='position:fixed;inset:0;width:100vw;height:100vh' onchange='document.title=\"Gewaehlt \"+f.files[0].name'>")
p = subprocess.Popen(["google-chrome", "--no-sandbox", "--no-first-run", "--test-type", "--password-store=basic", "--ozone-platform=wayland", f"--user-data-dir={T}/chr", str(C)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
RUN.append(p)
is_("Chrome offen", soon(lambda: any("Hochladen" in t for t in wins()), 20))
time.sleep(3)
w = next(w for t, w in wins().items() if "Hochladen" in t)
move(w["x"] + 300, w["y"] + w["h"] - 200)
time.sleep(.3)
click()
time.sleep(4)
shot("o5_chrome")
q("feld.geh('local:documents', '')")
time.sleep(1)
q("(() => { feld.o.waehle(feld.o.finde('Notizen')); bestaetige(); })()")
is_("Chrome bekommt die Datei", soon(lambda: any("Gewaehlt Notizen.txt" in t for t in wins()), 8))
print("alles ok" if not BAD else "FEHLER: " + ", ".join(BAD))
for z in RUN:
    z.terminate()
