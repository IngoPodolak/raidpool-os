"""Fremde Programme tragen Form, Glas und Knöpfe der eigenen: Browser mit Tabs, GTK 3 und GTK 4. Aufruf wie fenster_check.py, Bilder landen in BILD."""
import os
from pathlib import Path

R = Path(__file__).resolve().parent
exec((R / "fenster_check.py").read_text().split("def drag(")[0])
ev("const C=imports.gi.Clutter; global._vp=C.get_default_backend().get_default_seat().create_virtual_device(C.InputDeviceType.POINTER_DEVICE); 1")
B=os.environ["BILD"]
def shot(n): print(n, call("/org/gnome/Shell/Screenshot","org.gnome.Shell.Screenshot.Screenshot","false","false",f"{B}/{n}.png"))
import sys; sys.path.insert(0,str(R.parent / "desktop/lib")); import kleid
kleid.wear({"acc":"#6cc0f0","dark":True,"round":True,"glas":True})
T=os.environ["T"]
nm=subprocess.run(["gsettings","get","org.gnome.desktop.interface","gtk-theme"],capture_output=True,text=True).stdout.strip().strip("'")
os.makedirs(T+"/.config/gtk-3.0",exist_ok=True); open(T+"/.config/gtk-3.0/settings.ini","w").write(f"[Settings]\ngtk-theme-name={nm}\ngtk-icon-theme-name=RAIDPool\ngtk-decoration-layout=:minimize,maximize,close\n")
subprocess.run(["gsettings","set","org.gnome.desktop.wm.preferences","button-layout",":minimize,maximize,close"])
pr=T+"/chr/Default"; os.makedirs(pr); open(pr+"/Preferences","w").write(json.dumps({"extensions":{"theme":{}},"browser":{"custom_chrome_frame":True}}))
P=[]
def run(*a): P.append(subprocess.Popen(a,stdout=open("/tmp/fremd.log","a"),stderr=subprocess.STDOUT))
run("google-chrome","--no-sandbox","--force-dark-mode","--test-type","--password-store=basic","--no-first-run","--ozone-platform=wayland",f"--user-data-dir={T}/chr","--window-size=1000,650","data:text/html,<title>Testseite</title><body style='background:%23fff'><h1>Testseite</h1>")
time.sleep(9)
run("gnome-text-editor","--new-window"); time.sleep(4)
Path(T + "/g3.py").write_text('''import gi; gi.require_version("Gtk","3.0"); from gi.repository import Gtk
def a(app):
    w=Gtk.ApplicationWindow(application=app,title="Zwei"); h=Gtk.HeaderBar(title="Zwei (GTK 3)",show_close_button=True); w.set_titlebar(h)
    b=Gtk.Box(orientation=1,spacing=10,margin=20); b.add(Gtk.Label(label="Ein Programm mit GTK 3")); b.add(Gtk.Entry(text="Eingabe")); b.add(Gtk.Button(label="Knopf")); t=Gtk.TextView(); t.get_buffer().set_text("Text"); t.set_size_request(-1,120); b.add(t); w.add(b); w.set_default_size(700,400); w.show_all()
x=Gtk.Application(application_id="org.example.Zwei"); x.connect("activate",a); x.run()
''')
run("python3.12", T + "/g3.py"); time.sleep(3)
print({k:[w[x] for x in "xywh"] for k,w in wins().items()})
for i,(k,(x,y)) in enumerate({"Testseite":(300,60),"New":(900,720),"Zwei":(60,620)}.items()):
    ev(f"for(const a of global.get_window_actors()){{const w=a.meta_window; if((w.title||'').includes('{k}')) w.move_resize_frame(false,{x},{y},{'1100,640' if i==0 else '600,360'})}}")
time.sleep(3)
print(ev("global.get_window_actors().map(a=>[a.meta_window.title,a.meta_window.wm_class,a.meta_window.get_gtk_application_id()].join('/')).join(' | ')"))
time.sleep(1.5)
def kl(x,y):
    move(x,y); time.sleep(.4); key(1); time.sleep(.08); key(0); time.sleep(1.5)
def info(): return ev("JSON.stringify(global.get_window_actors().map(a=>a.meta_window).filter(w=>/Testseite/.test(w.title)).map(w=>[w.get_maximized(),w.minimized,w.get_frame_rect().x,w.get_frame_rect().width]))")
ev("for(const a of global.get_window_actors()){const w=a.meta_window; if(/Testseite/.test(w.title)) w.activate(0)}"); time.sleep(.6)
print("vorher",info()); kl(300+1100-50,80); print("groß",info()); shot("f2"); x=json.loads(json.loads(info()[7:-2])) if 0 else None
kl(1910-50,30); print("wieder klein",info())
kl(300+1100-82,80); print("klein",info())
ev("for(const a of global.get_window_actors()){const w=a.meta_window; if(/Testseite/.test(w.title)){w.unminimize();w.activate(0)}}"); time.sleep(1.5); shot("f3")
ev("Main.messageTray._banner?.destroy();1")
shot("f1")
kl(300+1100-18,80); print("zu",info())
print(open(pr+"/Preferences").read().count("system_theme"), json.loads(open(pr+"/Preferences").read()).get("extensions",{}).get("theme"))
ok = info() == "(true, '\"[]\"')"
print("alles ok" if ok else "FEHLER: Knöpfe")
for q in P: q.terminate()
