"""Zahl am Symbol in der Leiste, mit dem echten WhatsApp-Programm und einer nachgestellten Seite.
Aufruf: X11=1 WA=<whatsapp aus „cargo build“ von Whatsapp-Linux> CHECK=tests/zahl_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
WA, T, K = os.environ["WA"], os.environ["T"], "p:WordCraft"
ROW = '<div role="row"><span>{}</span><span aria-label="{}"></span>{}</div>'
page = Path(T, "seite.html")
page.write_text("<title>WhatsApp</title><h1>Nachgestellt</h1><div id=pane-side>" + ROW.format("Anna", "5 ungelesene Nachrichten", "") + ROW.format("Ben", "4 unread messages", "")
                + ROW.format("Gruppe", "20 ungelesene Nachrichten", '<i data-icon="muted"></i>') + "</div><script>setTimeout(()=>document.title='(2) WhatsApp',9000);let n=0;document.addEventListener('visibilitychange',()=>{if(!document.hidden&&++n===2)setTimeout(()=>document.title='WhatsApp',4000)})</script>")
env = Path(T, "wa.sh")
env.write_text(f"#!/bin/sh\nexport WHATSAPP_TEST_PAGE={page} WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1 WEBKIT_DISABLE_COMPOSITING_MODE=1\nexec {WA} \"$@\"\n")
env.chmod(0o755)
d = Path(os.environ["XDG_DATA_HOME"], "applications")
d.mkdir(parents=True, exist_ok=True)
(d / "whatsapp-linux.desktop").write_text(f"[Desktop Entry]\nType=Application\nName=WhatsApp\nExec={env}\nIcon=whatsapp-linux\nStartupWMClass=whatsapp\nActions=quit;\n\n[Desktop Action quit]\nName=Beenden\nExec={env} --quit\n")
num = lambda: e(f"const n=L._items.get('{K}').num;n.visible?n.text:'-'")  # noqa: E731
there = lambda: "true" == e("String(global.get_window_actors().some(a=>/^whatsapp$/i.test(a.meta_window.get_wm_class()??'')))")  # noqa: E731
active = lambda: "true" == e("String(/^whatsapp$/i.test(global.display.focus_window?.get_wm_class()??''))")  # noqa: E731
runs = lambda: subprocess.run(["pgrep", "-f", f"^{WA}"], capture_output=True).returncode == 0  # noqa: E731
time.sleep(4)
# ein Platz der nachgestellten Leiste steht für WhatsApp
e(f"const t=L.take.bind(L),f=d=>{{for(const x of d.l??[])if(x.k==='{K}')x.app='whatsapp-linux.desktop';return d}};L.take=(d,k)=>t(f(d),k);f(L._data);L._build();L.place();1")
is_("Ohne WhatsApp keine Zahl", num() == "-")
subprocess.Popen(f"{env} --background", shell=True, stdout=open("/tmp/wa.log", "w"), stderr=subprocess.STDOUT)
time.sleep(5)
is_("Hintergrundstart ohne Fenster", runs() and not there())
is_("Neue Nachrichten stehen am Symbol, stumme Chats nicht", soon(lambda: num() == "9", 15))
print("Zahl:", num())
is_("Dabei bleibt es ohne Fenster", not there())
shot("z1_zahl")
dock(K)
is_("Klick auf das Symbol zeigt das Fenster", soon(there, 8))
is_("und es ist vorn", soon(active, 5))
time.sleep(1.5)
shot("z2_fenster")
ev("for(const a of global.get_window_actors()) if(/^whatsapp$/i.test(a.meta_window.get_wm_class()??'')) a.meta_window.delete(global.get_current_time());1")
is_("Schließen blendet nur aus", soon(lambda: not there(), 5) and runs() and num() == "9")
dock(K)
is_("und ein Klick holt es wieder", soon(there, 8))
is_("Gelesen: Zahl verschwindet", soon(lambda: num() == "-", 15))
e("L.zahl._bus.emit_signal(null,'/x','com.canonical.Unity.LauncherEntry','Update',new imports.gi.GLib.Variant('(sa{sv})',['application://whatsapp-linux.desktop',{'count':new imports.gi.GLib.Variant('x',240),'count-visible':new imports.gi.GLib.Variant('b',true)}]));1")
is_("Große Zahlen bleiben kurz", soon(lambda: num() == "99+", 3))
dock(K, 3)
time.sleep(1.5)
shot("z3_menue")
x, y = map(float, e("const b=L._panel.box.get_children().find(b=>{const f=a=>a.text==='Beenden'||a.get_children().some(f);return f(b)});const [x,y]=b.get_transformed_position();`${x+60},${y+15}`").split(","))
tap(x, y)
is_("Beenden im Menü beendet es", soon(lambda: not runs(), 8))
raise SystemExit(bool(BAD))
