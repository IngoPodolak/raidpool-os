"""Misst, was die Oberfläche kostet. Ohne Grafikkarte rechnet der Prozessor alles, so zeigt seine Last jeden teuren Effekt.
Aufruf: CHECK=tests/tempo_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
pid=int(subprocess.check_output(["pgrep","-n","-x","gnome-shell"]))
HZ=os.sysconf("SC_CLK_TCK")
def cpu(p):
    s=open(f"/proc/{p}/stat").read().rsplit(")",1)[1].split(); return (int(s[11])+int(s[12]))/HZ
def web(): return sum(cpu(p) for p in map(int,subprocess.run(["pgrep","-f","WebKitWebProcess"],capture_output=True,text=True).stdout.split()))
def m(t,s=8):
    a,w=cpu(pid),web(); ev("global._n=0; global._nid??=global.stage.connect('after-paint',()=>global._n++);1"); time.sleep(s)
    print(f"{t:44} shell {100*(cpu(pid)-a)/s:6.1f}%  web {100*(web()-w)/s:6.1f}%  Bilder/s {float(ev('String(global._n)').split(chr(34))[1])/s:5.1f}",flush=True)
V='''import gi,sys; gi.require_version("Gtk","3.0"); gi.require_version("GdkPixbuf","2.0"); from gi.repository import Gtk,GLib,GdkPixbuf
GLib.set_prgname("Film"); w=Gtk.Window(title="Film"); w.set_titlebar(Gtk.HeaderBar(title="Film",show_close_button=True)); d=Gtk.Image(); w.add(d); n=[0]
P=[GdkPixbuf.Pixbuf.new(0,False,8,640,360) for _ in range(8)]; [p.fill(0x10203000*(i+1)&0xffffffff) for i,p in enumerate(P)]
def t(): n[0]+=1; d.set_from_pixbuf(P[n[0]%8]); return True
t(); GLib.timeout_add(33,t); w.show_all(); Gtk.main()'''
time.sleep(6); m("Ruhe, nur Schreibtisch")
p=subprocess.Popen([sys.executable,"-c",V]); time.sleep(4); print({k:[v[x] for x in "xywh"] for k,v in wins().items()})
m("Film 30 Bilder/s, nicht hinter dem Dock")
dock("files"); time.sleep(5); move(1000,50); time.sleep(1); print({k:[v[x] for x in "xywh"] for k,v in wins().items()})
m("dazu Dateien-Fenster (Glas)")
shot("film"); move(where("files"),1140); time.sleep(1.2); shot("dock"); move(1000,50); time.sleep(1)
p.kill(); time.sleep(1.5); m("nur Dateien-Fenster, Ruhe")
t0=cpu(pid); 
for i in range(160): ev(f"global._vp.notify_absolute_motion(imports.gi.GLib.get_monotonic_time(),{700+i*3},1140);1"); time.sleep(.03)
print("Maus über Dock", round(cpu(pid)-t0,2),"s")
