"""Uhr und Suche weichen Fenstern neben ihnen weich aus. Aufruf: CHECK=tests/weichen_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

_t = Path(__file__).with_name("tisch_check.py").read_text()
exec(_t[:_t.index("ORT = ")])  # noqa: S102


def feld(): return json.loads(t("JSON.stringify([T._feld.x,T._feld.width,T.layer.opacity,T._an?1:0])"))  # noqa: E704


t("globalThis._min=255;T.layer.connect('notify::opacity',()=>{globalThis._min=Math.min(globalThis._min,T.layer.opacity)});1")
f0 = feld()
subprocess.Popen([sys.executable, "-c", APP, "Eins"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(2.5)
drag(head("Eins"), (740, 45))
time.sleep(1.5)
is_("Solange die Auswahl offen ist, macht die Uhr Platz", feld()[3] == 0)
shot("x0_wahl")
tap(480, 1000)   # daneben klicken lässt den Platz frei
time.sleep(1.5)
is_("Neben einem halben Fenster ist in der Mitte kein Platz: nicht zu sehen", feld()[3] == 0)
shot("x1_halb")
breit = {}
for n, x in (("x2_schmal", 1240), ("x3_rand", 1420)):
    w = wins()["Eins"]
    drag((w["x"] - 1, w["y"] + 400), (x, 600))
    time.sleep(1.4)
    breit[n] = feld()
    print("   ", wins()["Eins"]["x"], feld())
    shot(n)
m = [f[0] + f[1] / 2 for f in (f0, *breit.values())]
is_("Immer genau in der Mitte", max(m) - min(m) < 2)
is_("Erst schmaler, mit Platz wieder voll breit", 300 < breit["x2_schmal"][1] < f0[1] and abs(breit["x3_rand"][1] - f0[1]) < 3)
is_("Beide Male zu sehen", breit["x2_schmal"][3] == breit["x3_rand"][3] == 1)
t("globalThis._min=255;1")
w = wins()["Eins"]
drag((w["x"] - 1, w["y"] + 400), (1240, 600))
time.sleep(1.4)
is_("Beim Ausweichen nie ausgeblendet", t("String(globalThis._min===255)") == "true")
sys.exit(1 if BAD else 0)
