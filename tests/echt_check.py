"""Eigene Programme als echte Fenster und die Tafeln, in einer echten GNOME-Sitzung ohne Bildschirm.
Aufruf: CHECK=tests/echt_check.py tests/fenster_check.sh <raidpool>"""
import os
import re
from pathlib import Path

exec(Path(__file__).with_name("fenster_check.py").read_text().split('for n in ("Eins", "Zwei"):')[0])  # noqa: S102
OUT = os.environ.get("BILD", "")


def shot(n):
    if OUT:
        call("/org/gnome/Shell/Screenshot", "org.gnome.Shell.Screenshot.Screenshot", "false", "false", f"{OUT}/{n}.png")


def e(js):
    r = ev("const L=Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock;" + js)
    return re.sub(r"""^\(true, '"?|"?'\)$""", "", r)


def where(k): return float(e(f"const i=L._items.get('{k}'); String(L._x+(i.c+i.shift)*L._k)"))  # noqa: E704


def click(b=1):
    for st in ("PRESSED", "RELEASED"):
        ev(f"global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),{b},imports.gi.Clutter.ButtonState.{st})")
        time.sleep(.05)


def tap(x, y, b=1):
    move(x, y)
    time.sleep(.5)
    click(b)


def dock(k, b=1):
    move(where(k), 1140)
    time.sleep(.6)
    tap(where(k), 1140, b)


def own(k): return next((w for w in wins().values() if (w.get("own") or {}).get("key") == k), None)  # noqa: E704


def soon(f, t=9):
    end = time.monotonic() + t
    while time.monotonic() < end:
        if f():
            return True
        time.sleep(.1)
    return False


def knob(k, n):
    """Knopf oben rechts, n = 0 ist Schließen."""
    w = own(k)
    tap(w["x"] + w["w"] - 30 - n * 39, w["y"] + 39 - 26 + 26)


time.sleep(6)   # das Fenster in Reserve lädt
t = time.monotonic()
dock("settings")
frames = []
for _ in range(9):
    f = wins()
    frames.append(1)
    shot(f"start{len(frames)}")
is_("Einstellungen sind ein echtes Fenster", soon(lambda: (own("settings") or {}).get("w", 0) > 800))
time.sleep(2)
shot("einstellungen")
w = own("settings")
drag((w["x"] + 700, w["y"] + 30), (900, 300))
n = own("settings")
is_("Am Kopf verschoben", abs(n["x"] - w["x"]) > 30 and abs(n["w"] - w["w"]) < 5)
move(own("settings")["x"] + 700, own("settings")["y"] + 30)
click()
time.sleep(.08)
click()
time.sleep(1.6)
n = own("settings")
is_("Doppelklick macht groß", n["w"] == 1900 and n["y"] == 10)
click()
time.sleep(.08)
click()
time.sleep(1.6)
is_("und wieder klein", own("settings")["w"] == w["w"])
drag((own("settings")["x"] + 700, own("settings")["y"] + 30), (790, 45))
at(own("settings")["title"], 965, 10, 945, 1078, "Über die Auswahl oben angedockt")
dock("files")
is_("Dateien füllen den freien Platz", soon(lambda: (own("files") or {}).get("w", 0) == 945 and own("files")["x"] == 10))
time.sleep(3)
shot("zwei")
drag((952, 600), (1200, 600))
is_("Gemeinsame Kante gezogen", abs(own("files")["w"] - 1188) < 12 and abs(own("settings")["x"] - 1208) < 12)
dock("files")
is_("Klick in der Leiste legt ab", soon(lambda: own("files")["min"], 3))
dock("files")
is_("und holt zurück", soon(lambda: not own("files")["min"], 3))
time.sleep(1)
knob("files", 1)
is_("Knopf macht groß", soon(lambda: own("files")["w"] == 1900, 3))
time.sleep(1)
knob("files", 3)
is_("Knopf legt ab", soon(lambda: own("files")["min"], 3))
time.sleep(1)
knob("settings", 0)
is_("Knopf schließt", soon(lambda: not own("settings"), 3))
t = time.monotonic()
time.sleep(3)
dock("settings")
is_("Noch einmal geöffnet", soon(lambda: (own("settings") or {}).get("w", 0) > 500))
time.sleep(2.5)
w = own("settings")
move(w["x"] + 900, w["y"] + 516)
shot("vor_hell")
tap(w["x"] + 1006, w["y"] + 517)
is_("Eckig gilt sofort auch für die Leiste", soon(lambda: e("String(L.look.square)") == "1", 4))
tap(w["x"] + 940, w["y"] + 517)
soon(lambda: e("String(L.look.square)") == "0", 4)
knob("settings", 2)
time.sleep(1.2)
shot("aufteilung")
tap(own("settings")["x"] + own("settings")["w"] - 330, own("settings")["y"] + 90)
time.sleep(1.5)
shot("aufgeteilt")
is_("Aufteilung über den Knopf gewählt", own("settings")["w"] < 1300)
call("/org/raidpool/Shell", "org.raidpool.Shell.Do", '{"pin":{"key":"settings","on":true,"ratio":1.78}}')
time.sleep(1)
n = own("settings")
is_("Miniatur in der Ecke", n["w"] == 440 and n["x"] > 1400 and n["pin"])
call("/org/raidpool/Shell", "org.raidpool.Shell.Do", '{"pin":{"key":"settings","on":false,"ratio":1.78}}')
time.sleep(1)
is_("und zurück", own("settings")["w"] > 440)
TELL = "Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj.tell(%s); 1"
call("/org/raidpool/Shell", "org.raidpool.Shell.Close", str(own("files")["id"]))
soon(lambda: not own("files"), 4)
time.sleep(2)
ev(TELL % "{k:'ein',key:'settings',do:'beside',id:'files'}")
is_("Aus einem Fenster ein zweites daneben geöffnet", soon(lambda: (own("files") or {}).get("w", 0) > 300 and own("files")["x"] >= own("settings")["x"] + own("settings")["w"], 8))
time.sleep(1.5)
was = {k: (own(k)["x"], own(k)["w"]) for k in ("files", "settings")}
top = subprocess.run("ps -eo pid,args --sort=start_time | grep WebKitWebProcess | grep -v grep | head -1 | awk '{print $1}'", shell=True, capture_output=True, text=True).stdout.strip()
os.kill(int(top), 9)   # die Startseite stürzt ab und lädt neu
time.sleep(9)
is_("Absturz der Startseite lässt die Fenster stehen", all(own(k) and (own(k)["x"], own(k)["w"]) == v for k, v in was.items()))
dock("files")
is_("und die Leiste kennt sie wieder", soon(lambda: own("files")["min"], 4))
shot("absturz")
ev("import('resource:///org/gnome/shell/ui/status/keyboard.js').then(m => {global._kb = m.getInputSourceManager();}); 1")
time.sleep(.5)
is_("Tastatur ist nach dem Anmelden eingeschaltet", "de" in str(ev("global._kb.currentSource?.id ?? 'keine'")))
ev("Main.sessionMode.pushMode('unlock-dialog'); 1")   # Bildschirm gesperrt: GNOME schaltet die Erweiterung ab
time.sleep(2)
ev("Main.sessionMode.popMode('unlock-dialog'); 1")
time.sleep(4)
is_("Nach dem Entsperren ist die Leiste wieder da", "true,true" in str(ev("(d => [d?._root.visible, d?._items.size > 9].join())(Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock)")))
n = own("files")["min"]
dock("files")
is_("und sie kennt die offenen Fenster", soon(lambda: own("files")["min"] != n, 4))
PICS = "const D = Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock, all = (a, l = []) => {if (/ImageContent/.test(String(a.content))) l.push(a.content); a.get_children().forEach(x => all(x, l)); return l;}, now = [...all(D._stat), ...all(D._front), ...all(D._root)];"
ev(PICS + "global._old = new Set(now); 1")
ev("global.display.emit('gl-video-memory-purged'); 1")   # Grafikspeicher weg, wie nach dem Ruhezustand
time.sleep(6)
is_("Nach dem Ruhezustand sind alle Symbole neu", "0,true" in str(ev(PICS + "[now.filter(x => global._old.has(x)).length, now.length > 9].join()")))
ev("Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj.dockGone(); 1")
time.sleep(1)
is_("Ohne native Leiste geht alles weiter", own("settings") is not None)
shot("reserve")
sys.exit(1 if BAD else 0)
