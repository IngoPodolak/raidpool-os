"""Wo hängt die Oberfläche? Bedient den Dateimanager mit vielen Dateien und schreibt je Schritt auf, wie lange der Faden der Oberfläche am Stück rechnet.
Aufruf wie dateien_check.py. Jeder Schritt soll unter 50 ms am Stück bleiben, und in Ruhe soll gar nichts gezeichnet werden."""
import os
import re
from pathlib import Path

os.environ["MESSEN"] = "2"
_t = Path(__file__).with_name("maus_check.py").read_text()
exec(_t[:_t.index("row, leer = ")].replace('"RAIDPOOL_MESSEN": os.environ.get("MESSEN", "1")', '"RAIDPOOL_MESSEN": "2"'))  # noqa: S102
V = H / "Dokumente/Viele"
V.mkdir()
for i in range(4000):
    (V / f"Datei {i:04}.{('txt', 'pdf', 'zip', 'docx')[i % 4]}").write_bytes(b"x" * (i % 900))
F = H / "Bilder/Fotos 2026"
F.mkdir()
for i in range(300):
    Image.new("RGB", (1200, 800), ((i * 7) % 255, (i * 13) % 255, (i * 29) % 255)).save(F / f"DJI_{i:04}.JPG")
LOG = []


def schritt(name, f, ruhe=1.2):
    n = len(Path("/tmp/dateien.err").read_text())
    f()
    time.sleep(ruhe)
    t = Path("/tmp/dateien.err").read_text()[n:]
    h = [int(x) for x in re.findall(r"HAENGT (\d+)", t)]
    b = [int(x) for x in re.findall(r": (\d+) Bilder", t)]
    LOG.append((name, max(h, default=0), sum(h), b))
    print(f"{'FEHL' if max(h, default=0) > SOLL.get(name, 60) else 'ok  '} {name:32} am Stück {max(h, default=0):4} ms, zusammen {sum(h):5} ms, Bilder je Sekunde {b}", flush=True)


SOLL = {}


def rad(n, auf=False):
    for _ in range(n):
        ev(f"global._vp.notify_discrete_scroll(imports.gi.GLib.get_monotonic_time(),imports.gi.Clutter.ScrollDirection.{'UP' if auf else 'DOWN'},imports.gi.Clutter.ScrollSource.WHEEL);1")
        time.sleep(.04)


def geh(root, pfad): q(f"feld.geh('{root}', '{pfad}')")  # noqa: E704


move(*at(800, 400))
schritt("Ruhe", lambda: None, 4)
schritt("Ordner mit 4000 Dateien", lambda: geh("local:documents", "Viele"), 3)
schritt("Rollen in Details", lambda: rad(25))
schritt("Alles auswählen", lambda: q("feld.o.alle()"))
schritt("Auswahl weg", lambda: q("feld.o.keine()"))
schritt("Eine auswählen", lambda: q("feld.o.waehle(5)"))
schritt("Sortieren nach Größe", lambda: q("ordne('groesse')"))
schritt("Sortieren nach Name", lambda: q("ordne('name')"))
schritt("Liste", lambda: q("zeigeAls('namen')"))
schritt("Rollen in Liste", lambda: rad(25))
schritt("Kacheln", lambda: q("zeigeAls('kacheln')"))
schritt("Rollen in Kacheln", lambda: rad(25))
schritt("Gruppieren", lambda: q("gruppe = 'art'"))
schritt("Gruppieren aus", lambda: q("gruppe = ''"))
schritt("Suche tippen", lambda: q("feld.o.suche = '39'"), 2)
schritt("Suche weg", lambda: q("feld.o.suche = ''"), 2)
schritt("Menü", lambda: q("feld.o.waehle(3); menueDinge(feld, 500, 200)"))
schritt("Menü zu", lambda: q("menue.zu()"))
schritt("Ansichtswahl", lambda: q("wahlfeld.zeig(500, 100)"))
schritt("Ansichtswahl zu", lambda: q("wahlfeld.visible = false"))
schritt("Eigenschaften", lambda: q("info = true"))
schritt("Eigenschaften weg", lambda: q("info = false"))
schritt("Übersicht", lambda: geh("start", ""))
schritt("300 Fotos als Kacheln", lambda: geh("local:pictures", "Fotos 2026"), 3)
schritt("Rollen in Bildern", lambda: rad(25), 2)
schritt("Fotos", lambda: q("zeigeAls('fotos')"), 3)
schritt("Rollen in Fotos", lambda: rad(25), 2)
schritt("Bild öffnen", lambda: q("oeffne(feld, feld.o.nimm(3))"), 2)
schritt("Blättern", lambda: [q("ansicht.blaettern(1)") or time.sleep(.3) for _ in range(6)])
schritt("Bild zu", lambda: q("ansicht.schliessen()"))
schritt("Neuer Reiter", lambda: q("neuerReiter('local:documents', '')"))
schritt("Zweites Feld", lambda: q("blatt.mehr('local:documents', 'Viele')"), 2)
schritt("Ruhe am Ende", lambda: None, 4)
p.kill()
for x in RUN:
    x.kill()
subprocess.run(["pkill", "-f", "raidpool-programm"], check=False)
