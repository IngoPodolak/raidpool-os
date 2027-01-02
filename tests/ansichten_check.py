"""Ansichten, Sortieren, Gruppieren, Ordnerauswahl, Packen, Teilen, Seitenbaum und Übertragungen im Dateimanager.
Aufruf wie dateien_check.py, Bilder landen in BILD."""
import os
from pathlib import Path

_t = Path(__file__).with_name("maus_check.py").read_text()
exec(_t[:_t.index("row, leer = ")])  # noqa: S102
import math
import random

from PIL import ImageDraw

B = H / "Bilder"
random.seed(4)
for k in range(26):   # Testfotos mit Aufnahmedatum
    im = Image.new("RGB", (900, 600) if k % 3 else (600, 900))
    dr = ImageDraw.Draw(im)
    a, z = [tuple(random.randint(20, 235) for _ in range(3)) for _ in range(2)]
    for y in range(im.height):
        t = y / im.height
        dr.line([(0, y), (im.width, y)], fill=tuple(int(a[i] + (z[i] - a[i]) * t) for i in range(3)))
    dr.polygon([(0, im.height)] + [(x, im.height * .7 + 70 * math.sin(x / 90 + k)) for x in range(0, im.width + 1, 10)] + [(im.width, im.height)], fill=tuple(c // 3 for c in z))
    ex = im.getexif()
    ex[0x0132], ex[0x0110] = f"2026:{12 - k // 9:02d}:{28 - k:02d} 1{k % 9}:20:00", "Testkamera"
    (B / ("Urlaub 2026" if k % 2 else ".")).mkdir(exist_ok=True)
    im.save(B / ("Urlaub 2026" if k % 2 else ".") / f"DJI_{k:04d}.JPG", exif=ex)
D = H / "Dokumente"
for _n in ("Bericht.docx", "Liste.xlsx"):   # falls keine Vorlagen mitgegeben sind
    if not (D / _n).exists():
        (D / _n).write_bytes(bytes(3000))


def neu(pfad):   # anderen Ordner in einem neuen Fenster, das alte geht zu
    global p
    p.kill()
    time.sleep(.5)
    p = subprocess.Popen([PROG, "dateien", str(pfad)], env=env, stderr=err)
    soon(lambda: win())
    time.sleep(3)


def menue(t):
    """Eintrag des offenen Menüs wählen wie mit der Maus."""
    q(f"(() => {{ const x = menue.l.find(x => x.t && x.t.startsWith('{t}')); if (!x || x.aus) throw new Error('kein Eintrag {t}: ' + menue.l.map(x => x.t)); menue.nimm(x); }})()")
    time.sleep(.5)


def rechts(name):
    """Datei wählen und ihr Menü öffnen."""
    q(f"(() => {{ const o = feld.o; for (let i = 0; i < o.anzahl; i++) if (o.nimm(i).name === '{name}') o.waehle(i); menueDinge(feld, 500, 260); }})()")
    time.sleep(.4)


def strg(k):
    key(k, "Control_L")
    time.sleep(1.2)


neu(B)
shot("s1_liste")
strg("4")
time.sleep(2.5)
shot("s2_fotos")
strg("2")
time.sleep(1.5)
shot("s3_kacheln")
strg("3")
neu(B / "Urlaub 2026")
strg("3")
shot("s4_spalten")
strg("1")
p.kill()
# Einstellungen bleiben: Gruppen und Spalten über die Datei setzen, wie es das Menü tut
cfg = next(iter(H.glob(".config/raidpool-os/dateimanager.conf")))
c = cfg.read_text()
for k, v in {"gruppe": "art", "spalten": "art,zeit,aufnahme,masse,groesse", "haken": "true", "dichte": "eng", "sicht": "liste"}.items():
    c = re.sub(rf"(?m)^{k}=.*\n?", "", c) + f'{k}="{v}"\n'
cfg.write_text(c)
neu(D)
strg("a")
shot("s5_gruppen")
key("Escape")
neu(B)
time.sleep(2)
shot("s6_merkmale")
cfg.write_text(re.sub(r"(?m)^(gruppe|haken|dichte|spalten)=.*\n?", "", cfg.read_text()))
neu(D)
move(*at(X + 200, Y0 + 20 + 46 * 3))
click(3)
time.sleep(.6)
shot("s7_menue")
key("Escape")
tap(*at(1128, 93))
time.sleep(.6)
shot("s8_ansicht")
key("Escape")
q("klappe('local:documents', '')")
time.sleep(1)
shot("s9_baum")
is_("Seitenbaum klappt auf", q("seite.l.filter(x => x.tief).map(x => x.name).join()") == "Briefe,Rechnungen 2026")
# ---------- Kopieren und Verschieben nach …, Rückgängig
rechts("Bericht.docx")
menue("Verschieben nach")
time.sleep(1)
q("zielwahl.geh('local:documents', 'Briefe')")
time.sleep(1)
shot("s10_ziel")
q("zielwahl.nimm()")
is_("Verschieben nach …", soon(lambda: (D / "Briefe/Bericht.docx").exists() and not (D / "Bericht.docx").exists()))
time.sleep(.5)
key("z", "Control_L")
is_("Strg+Z bringt es zurück", soon(lambda: (D / "Bericht.docx").exists() and not (D / "Briefe/Bericht.docx").exists()))
time.sleep(1)
# ---------- Packen und Entpacken mit Kennwort
rechts("Liste.xlsx")
menue("Packen")
q("packen.inhalt")
text("geheim")
shot("s11_packen")
key("Return")
is_("Packen", soon((D / "geheim.zip").exists))
time.sleep(1)
rechts("geheim.zip")
menue("Entpacken")
shot("s12_unter")
menue("In neuen Ordner")
is_("Entpacken", soon((D / "geheim/Liste.xlsx").exists))
# ---------- Link teilen
q("feld.geh('pool:p1', '')")
time.sleep(1)
rechts("Ablage")
menue("Link teilen")
time.sleep(.6)
q("teilen.nimm()")
time.sleep(1)
shot("s13_teilen")
is_("Link steht da", q("teilen.da.length") == "1")
key("Escape")
# ---------- Übertragungen
subprocess.run(["fallocate", "-l", "3G", str(H / "Videos/gross.bin")], check=True)
q("dienst.tu('x/packen', {root: 'local:videos', path: '', names: ['gross.bin'], name: 'gross.zip', format: 'zip'}); zeigAuftraege()")
time.sleep(.7)
q("dienst.tu('x/anhalten', {alle: true, an: true})")
time.sleep(.6)
shot("s14_auftraege")
is_("Anhalten", soon(lambda: q("auftraege.laufend.map(x => x.state).join()") == "pausiert"))
q("dienst.tu('x/abbrechen', {id: auftraege.laufend[0].id})")
is_("Abbrechen", soon(lambda: q("auftraege.laufend.length") == "0"))
is_("nichts Halbes bleibt liegen", soon(lambda: not [x for x in (H / "Videos").iterdir() if "gross.zip" in x.name]))
q("auftraege.visible = false")
# ---------- Gruppen nach dem Aufnahmemonat
q("feld.geh('local:pictures', ''); zeigeAls('fotos')")
is_("Fotos nach Aufnahmemonat", soon(lambda: int(q("feld.o.koepfe(feld.o.anzahl - 1)")) > 2))
time.sleep(1)
shot("s2_fotos")
q("zeigeAls('medien'); feld.geh('local:videos', '')")
time.sleep(2)
shot("s15_medien")
q("zeigeAls('liste')")
p.kill()
# Spalten tief
(B / "Urlaub 2026/Strand/Abend").mkdir(parents=True)
shutil.copy(B / "DJI_0000.JPG", B / "Urlaub 2026/Strand/Abend")
neu(B / "Urlaub 2026/Strand/Abend")
strg("3")
shot("s11_spalten")
strg("1")
p.kill()
print("FEHLER:" if BAD else "alles ok", *BAD)
