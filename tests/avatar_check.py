"""Symbol des Avatars im Statusfeld, mit dem echten Programm und einem nachgestellten Home Assistant.
Aufruf: X11=1 AVATAR=<Ordner desktop aus IngoPodolak/Avatar> CHECK=tests/avatar_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
AV, T = os.environ["AVATAR"], os.environ["T"]
js = lambda x: e("const A=L.avatar;" + x).replace(chr(92), "")  # noqa: E731


def calm():
    """Das nachgestellte Home Assistant schickt von sich aus eine Meldung, die das Programm im Testbetrieb selbst schließt."""
    time.sleep(22)
    for _ in range(6):
        if st("open") != "true":
            return
        js("A.run('close');1")
        time.sleep(2)


st = lambda k: js(f"String(A.state?.{k})")  # noqa: E731


def face():
    x, y, w = map(float, js("const [x,y]=L._face.get_transformed_position();`${x},${y},${L._face.width}`").split(","))
    return x + w / 2, y + w / 2


def pick(t):
    x, y = map(float, js(f"const b=L._panel.box.get_children().find(b=>{{const f=a=>a.text==='{t}'||a.get_children().some(f);return f(b)}});const [x,y]=b.get_transformed_position();`${{x+60}},${{y+15}}`").split(","))
    tap(x, y)
    time.sleep(1)


time.sleep(5)
if k := os.environ.get("SKAL"):   # Größe der Anzeige in Prozent, wie auf dem Laptop eingestellt
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
    import screen
    from gi.repository import Gio, GLib
    g = lambda: (Gio, GLib, None)  # noqa: E731
    for m in screen.show(g):
        print("Größe", m)
        screen.change(g, m["id"], int(k))
    time.sleep(4)
is_("Ohne Avatar kein Symbol", js("String(L._face.get_parent())") == "null")
run = Path(T, "avatar.sh")
run.write_text(f"#!/bin/sh\ncd {AV}\nexport XDG_SESSION_TYPE=wayland AVATAR_TEST_STAY=1 XDG_CURRENT_DESKTOP=raidpool:GNOME\nexec node test/fake.js {T}/av node_modules/electron/dist/electron . --no-sandbox --hidden --lang=de {os.environ.get('EXTRA', '')} \"$@\" >{T}/av.log 2>&1\n")
run.chmod(0o755)
d = Path(os.environ["XDG_DATA_HOME"], "applications")
d.mkdir(parents=True, exist_ok=True)
(d / "avatar-desktop.desktop").write_text(f"[Desktop Entry]\nType=Application\nName=Avatar\nExec={run}\nIcon=avatar-desktop\nStartupWMClass=Avatar\n")
is_("Nach der Installation steht das Symbol da", soon(lambda: js("String(!!L._face.get_parent())") == "true", 15))
time.sleep(1)
shot("a1_aus")
tap(*face())
is_("Klick startet den Avatar", soon(lambda: js("String(!!A.state)") == "true", 40))
is_("Er verbindet sich", soon(lambda: st("link") == "up", 40))
print(js("JSON.stringify(A.state)"))
is_("Das Gespräch beginnt gleich", soon(lambda: st("open") == "true", 15))
time.sleep(3)
shot("a2_gespraech")
calm()
tap(*face())
soon(lambda: st("open") == "true", 10)
time.sleep(3)
shot("a2b_gespraech")
print("Fenster", ev("JSON.stringify(global.get_window_actors().filter(a=>/^avatar/i.test(a.meta_window.get_wm_class()??'')).map(a=>[a.meta_window.get_client_type(),a.mapped,a.width,a.height]))"))
tap(*face())
is_("Noch ein Klick beendet es", soon(lambda: st("open") == "false", 10))
time.sleep(1)
shot("a3_bereit")
tap(*face(), 3)
time.sleep(1.2)
shot("a4_menue")
tap(*face())
time.sleep(1)
is_("Klick auf das Symbol schließt das Menü, ohne ein Gespräch", js("String(!L._panel)") == "true" and st("open") == "false")
q = st("quiet")
tap(*face(), 3)
time.sleep(1)
pick("Meldungen pausieren")
is_("Meldungen pausieren wirkt", soon(lambda: st("quiet") != q, 5))
tap(*face(), 3)
time.sleep(1)
pick("Einstellungen")
is_("Einstellungen öffnen sich", soon(lambda: "true" in ev("String(global.get_window_actors().some(a=>/Einstellungen/.test(a.meta_window.title??'')))"), 10))
is_("und stehen nicht in der Leiste", not any("Avatar" in t for t in wins()))
time.sleep(1.5)
shot("a5_einstellungen")
ev("global.get_window_actors().find(a=>/Einstellungen/.test(a.meta_window.title??'')).meta_window.delete(global.get_current_time())")
js("A._press&&global.display.emit('accelerator-activated',[...A._keys.keys()][0],null,0);1")
print("Tasten", js("JSON.stringify([...A._keys.values()])"))
x, y = map(float, js("const [x,y]=L._sBox.get_transformed_position(),w=L._sBox.width; `${x+w-40},${y+40}`").split(","))
time.sleep(2)
if st("open") == "true":
    tap(*face())
    time.sleep(1.5)
tap(x, y)
time.sleep(1.5)
is_("Daneben öffnet sich weiter das Schnellmenü", js("L._panel?.constructor.name") == "Schnell")
shot("a6_schnell")
tap(x, y)
time.sleep(1)
tap(*face(), 3)
time.sleep(1)
pick("Beenden")
is_("Beenden beendet ihn, das Symbol bleibt", soon(lambda: js("String(!A.state&&!!L._face.get_parent())") == "true", 10))
b = Path(T, "av/bericht.log")
soon(b.exists, 5)
print(b.read_text() if b.exists() else "kein Bericht")
is_("Er meldet einmal, dass seine Fenster zu sehen sind", b.exists() and "in Ordnung" in b.read_text())
ton = Path(T, "av/ton.json")
print(ton.read_text() if ton.exists() else "kein Ton")
is_("Das Mikrofon kommt an", ton.exists())
is_("Die Figur kann gezeichnet werden", "WebGL" not in Path(T, "av/page.log").read_text())
os.system(f"cp {T}/av.log /tmp/av.log; cp {T}/av/page.log /tmp/page.log 2>/dev/null")
raise SystemExit(bool(BAD))
