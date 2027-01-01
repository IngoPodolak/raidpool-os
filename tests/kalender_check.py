"""Das Programm Kalender mit nachgestelltem Home Assistant (KAL=1). Aufruf wie dateien_check.py."""
from pathlib import Path

_t = Path(__file__).with_name("fotos_check.py").read_text()
exec(_t[:_t.index('if __name__ == "__main__" and')])  # noqa: S102
AUS = Path(os.environ.get("TMPDIR", "/tmp")) / "fake_kal_aus"
AUS.unlink(missing_ok=True)
TITEL = "Kalender"


def druck(an): ev(f"global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.{'PRESSED' if an else 'RELEASED'})")  # noqa: E704


def zieh(a, b):
    move(*a)
    time.sleep(.2)
    druck(True)
    for i in range(1, 13):
        move(a[0] + (b[0] - a[0]) * i / 12, a[1] + (b[1] - a[1]) * i / 12)
        time.sleep(.03)
    time.sleep(.2)
    druck(False)
    time.sleep(.6)


def anz(n): return int(q(f"alle.filter(e => e.n === '{n}').length"))  # noqa: E704


starte("kalender")
is_("Termine da", soon(lambda: int(q("liste.length")) > 10, 20))
is_("Fünf Kalender, der laute ist aus", q("cals.length") == "5" and q("sichtbar('calendar.paket_zustellung')") == "false")
time.sleep(1)
shot("k1_monat")
q("art = 'woche'")
time.sleep(1.2)
shot("k2_woche")
w0 = win()
# Lage des Rasters: links 54 im Inhalt, oben 56 + Ganztagszeilen; aus dem Programm selbst gelesen
q("gehe('neu')")
time.sleep(.6)
shot("k3_neu")
is_("Blatt offen", q("form.visible") == "true")
q("form.cal = 'lokal'")
for c in "Test":
    key(c)
key("Return")
is_("Auf dem Laptop eingetragen", soon(lambda: anz("Test") == 1))
q("bearbeite(alle.find(e => e.n === 'Zahnarzt'))")
time.sleep(.5)
shot("k4_aendern")
q("form.rule = 'FREQ=MONTHLY'; form.fertig()")
is_("Auf dem Server geändert", soon(lambda: q("alle.filter(e => e.n === 'Zahnarzt')[0].rule") == "FREQ=MONTHLY"))
q("loesche(alle.find(e => e.uid === 'serie'))")
time.sleep(.5)
shot("k5_serie")
n = anz("Wochenstart")
q("(() => { const f = frage.d.mehr[1].f; frage.weg(); f(); })()")
is_("Serie ab hier gelöscht", soon(lambda: anz("Wochenstart") < n))
# Ziehen im Raster
g = json.loads(q("JSON.stringify(raster())"))
print(g)
X, Y = w0["x"] + g["x"], w0["y"] + g["y"]
v = int(q("alle.length"))
zieh((X + g["b"] * 5.5, Y + g["st"] * 1.02), (X + g["b"] * 5.5, Y + g["st"] * 3.02))
is_("Aufziehen öffnet neuen Termin", q("form.visible") == "true" and q("Math.round((form.z_ - form.a) / 36e5)") == "2")
shot("k6_gezogen")
key("Escape")
time.sleep(.4)
t = json.loads(q("JSON.stringify((() => { const e = alle.find(e => e.n === 'Fußball'), d = new Date(e.s); return {s: e.s, h: d.getHours(), i: (d.getDay() + 6) % 7}; })())"))
q("rasterZu(16)")
time.sleep(.6)
g = json.loads(q("JSON.stringify(raster())"))
y = w0["y"] + g["y"] + (t["h"] + .3) * g["st"] - g["r"]
zieh((X + g["b"] * (t["i"] + .5), y), (X + g["b"] * (t["i"] + 1.5), y + g["st"]))
is_("Termin verschoben: ein Tag und eine Stunde", soon(lambda: q("String(alle.find(e => e.n === 'Fußball').s - " + str(t["s"]) + ")") == str(25 * 3600000)))
time.sleep(.5)
shot("k7_verschoben")
q("rasterZu(8)")
time.sleep(.5)
g = json.loads(q("JSON.stringify(raster())"))
tap(X + g["b"] * 1.5, w0["y"] + g["y"] + 9.3 * g["st"] - g["r"])
time.sleep(.6)
is_("Karte zum Termin", q("karte.e.n") == "Zahnarzt")
shot("k8_karte")
key("Escape")
q("art = 'tag'")
time.sleep(1)
shot("k9_tag")
q("art = 'liste'")
time.sleep(1)
shot("ka_liste")
q("wort = 'zahn'; lade()")
is_("Suche", soon(lambda: q("liste.every(e => e.n === 'Zahnarzt') && liste.length > 0") == "true"))
q("wort = ''; art = 'monat'")
time.sleep(1)
q("gehe('k:calendar.arbeit')")
time.sleep(1)
m = int(q("alle.length"))
AUS.touch()
starte("kalender")
is_("Ohne Server ist alles noch da", soon(lambda: q("off") == "true" and int(q("alle.length")) >= m, 20))
is_("Ausgeblendeter Kalender bleibt aus", q("sichtbar('calendar.arbeit')") == "false")
is_("Kein Hinweis auf Fehler", q("fehler") == "")
time.sleep(.8)
shot("kb_offline")
AUS.unlink()
q("blaettern(1)")
time.sleep(1.2)
shot("kc_naechster")
print("FEHLER:" if BAD else "alles ok", BAD or "")
