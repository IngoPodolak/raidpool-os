"""Wie viel kostet ein Video in einem Fenster? Der Schreibtisch darf nur das Videobild und den Kopf neu zeichnen, nie das ganze Fenster.
Aufruf: CHECK=tests/video_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path
T = Path(__file__).resolve().parent
exec((T/"echt_check.py").read_text().split("time.sleep(6)")[0])
pid=int(subprocess.check_output(["pgrep","-n","-x","gnome-shell"])); HZ=os.sysconf("SC_CLK_TCK")
def cpu(p):
    s=open(f"/proc/{p}/stat").read().rsplit(")",1)[1].split(); return (int(s[11])+int(s[12]))/HZ
def m(t):
    """Mittlerer Wert aus acht Sekunden, einzelne Spitzen beim Anlaufen zählen nicht."""
    l = []
    for _ in range(8):
        a=cpu(pid); ev("global._n=0; global._nid??=global.stage.connect('after-paint',()=>global._n++);1"); time.sleep(1)
        n=float(ev('String(global._n)').split(chr(34))[1]); l.append((1000*(cpu(pid)-a)/max(n,1), n))
    ms, n = sorted(l)[4]
    print("FEHL" if t != "Ruhe" and (ms > 15 or n < 25) else "ok", f"{t:30} {ms:6.1f} ms je Bild, {n:.0f} Bilder/s", flush=True)
V='''import gi,sys; gi.require_version("Gtk","3.0"); from gi.repository import Gtk,GLib
GLib.set_prgname(sys.argv[1]); w=Gtk.Window(title="Film"); w.set_default_size(1700,1000); f=Gtk.Fixed(); d=Gtk.DrawingArea(); d.set_size_request(1280,720); f.put(d,100,150); w.add(f); n=[0]
w.set_titlebar(Gtk.HeaderBar(title="Film",show_close_button=True))
def p(_w,c): n[0]+=1; c.set_source_rgb((n[0]*7%255)/255,.3,.5); c.paint()
d.connect("draw",p)
def t(): d.queue_draw(); return True
GLib.timeout_add(33,t); w.show_all()
if len(sys.argv)>2: w.maximize()
Gtk.main()'''
def info(): return ev("""JSON.stringify(global.get_window_actors().map(a=>[a.meta_window.wm_class,a.meta_window.get_frame_rect().x,a.meta_window.get_frame_rect().y,a.meta_window.get_frame_rect().width,a.meta_window.get_frame_rect().height,a.get_effects().map(e=>e.name+':'+e.constructor.name)]))""")
time.sleep(6); m("Ruhe")
for name,mx in (("google-chrome",0),("google-chrome",1)):
    p=subprocess.Popen([sys.executable,"-c",V,name]+(["x"] if mx else [])); time.sleep(5)
    m(f"{name} {'groß' if mx else 'klein'}")
    p.kill(); time.sleep(2)
