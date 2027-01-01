"""Symbol von QuadCastSync im Statusfeld, mit dem echten Programm ohne angestecktes Mikrofon.
Aufruf: X11=1 QUAD=<Ordner linux aus IngoPodolak/quadcast-sync> CHECK=tests/quad_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
QC, T = os.environ["QUAD"], os.environ["T"]
js = lambda x: e("const A=L.quad;" + x).replace(chr(92), "")  # noqa: E731
title = lambda t: f"String(global.get_window_actors().some(a=>/{t}/.test(a.meta_window.title??'')))"  # noqa: E731


def face():
    x, y, w = map(float, js("const [x,y]=L._mic.get_transformed_position();`${x},${y},${L._mic.width}`").split(","))
    return x + w / 2, y + w / 2


def pick(t):
    x, y = map(float, js(f"const b=L._panel.box.get_children().find(b=>{{const f=a=>a.text==='{t}'||a.get_children().some(f);return f(b)}});const [x,y]=b.get_transformed_position();`${{x+60}},${{y+15}}`").split(","))
    tap(x, y)
    time.sleep(1)


time.sleep(5)
is_("Ohne QuadCastSync kein Symbol", js("String(L._mic.get_parent())") == "null")
run = Path(T, "quad.sh")
run.write_text(f"#!/bin/sh\nexec python3.12 -I -c 'import sys; sys.path.insert(0, \"{QC}\"); sys.argv[0] = \"quadcast-sync\"; from quadcast_sync.app import main; main()' \"$@\" >>{T}/qc.log 2>&1\n")
run.chmod(0o755)
d = Path(os.environ["XDG_DATA_HOME"], "applications")
d.mkdir(parents=True, exist_ok=True)
(d / "quadcast-sync.desktop").write_text(f"[Desktop Entry]\nType=Application\nName=QuadCastSync\nExec={run} settings\nIcon=quadcast-sync\nStartupWMClass=quadcast-sync\n")
is_("Nach der Installation steht das Symbol da", soon(lambda: js("String(!!L._mic.get_parent())") == "true", 15))
time.sleep(1)
shot("q1_aus")
tap(*face())
is_("Klick startet das Programm", soon(lambda: js("String(!!A.state)") == "true", 20))
print(js("JSON.stringify(A.state)"), ev("JSON.stringify(global.get_window_actors().map(a=>[a.meta_window.title,a.meta_window.get_wm_class()]))"))
is_("und öffnet die Einstellungen", soon(lambda: "true" in ev(title("QuadCastSync")), 10))
time.sleep(2)
shot("q2_einstellungen")
is_("Sie stehen nicht in der Leiste", not any("QuadCast" in (t or "") for t in wins()))
js("for(const a of global.get_window_actors()) if(/QuadCast/.test(a.meta_window.title??'')) a.meta_window.delete(global.get_current_time());1")
time.sleep(1.5)
is_("Fenster zu, das Programm läuft weiter", js("String(!!A.state)") == "true" and "false" in ev(title("QuadCastSync")))
tap(*face(), 3)
time.sleep(1.2)
shot("q3_menue")
tap(*face())
time.sleep(1)
is_("Klick auf das Symbol schließt das Menü", js("String(!L._panel)") == "true")
tap(*face(), 3)
time.sleep(1)
pick("Einstellungen")
is_("Einstellungen über das Menü", soon(lambda: "true" in ev(title("QuadCastSync")), 10))
js("for(const a of global.get_window_actors()) if(/QuadCast/.test(a.meta_window.title??'')) a.meta_window.delete(global.get_current_time());1")
time.sleep(1)
tap(*face(), 3)
time.sleep(1)
pick("Schnellmenü")
time.sleep(1.5)
shot("q4_schnell")
is_("Schnellmenü steht über dem Statusfeld", js("const w=global.get_window_actors().map(a=>a.meta_window).find(w=>/Schnellmenü/.test(w.title??'')),r=w?.get_frame_rect();String(!!r&&Math.abs(r.x+r.width-L._stat.x-L._stat.width)<3&&r.y+r.height<=L._stat.y&&r.y>200)") == "true")
js("A._state={v:1,state:'Aktiv',color:'FF0000',muted:false,connected:true};A._tell();1")
time.sleep(1)
shot("q5_rot")
js("A._state={v:1,state:'Mikrofon stumm',color:'000000',muted:true,connected:true};A._tell();1")
time.sleep(1)
shot("q6_stumm")
tap(*face(), 3)
time.sleep(1)
pick("Beenden")
is_("Beenden beendet es, das Symbol bleibt", soon(lambda: js("String(!A.state&&!!L._mic.get_parent())") == "true", 10))
tap(*face())
is_("Ein Klick startet es wieder", soon(lambda: js("String(!!A.state)") == "true", 20))
os.system(f"cp {T}/qc.log /tmp/qc.log")
raise SystemExit(bool(BAD))
