"""Der Schreibtisch aus GNOME: Uhr, Suche und Hinweise über der Startseite, unter allen Fenstern.
Aufruf: CHECK=tests/tisch_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102


def t(x): return e("const S=Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj,T=S.tisch,P=L._panel;" + x).replace(chr(92), "")  # noqa: E704


def taste(*k):
    for x in k:
        for a in ("PRESSED", "RELEASED"):
            ev(f"(global._kb??=imports.gi.Clutter.get_default_backend().get_default_seat().create_virtual_device(imports.gi.Clutter.InputDeviceType.KEYBOARD_DEVICE)).notify_keyval(imports.gi.GLib.get_monotonic_time(),{x if isinstance(x, int) else ord(x)},imports.gi.Clutter.KeyState.{a})")
        time.sleep(.12)


def bis(x, want="true", sec=12):
    end = time.time() + sec
    while time.time() < end:
        v = t(x)
        if v == want:
            return True
        time.sleep(.3)
    print("   ", v)
    return False


is_("Uhr und Suche kommen von GNOME", bis("String(!!T?._an&&T.layer.opacity===255)", sec=40))
time.sleep(2)
shot("t_start")
ORT = "const g=global.window_group.get_children(),a=S.startActor();"
is_("Direkt über der Startseite", t(ORT + "String(g.indexOf(T.layer)-g.indexOf(a))") == "1")
t("T.nimm({...T._d,chips:[{i:0,r:[860,690,120,38],t:'1 Licht an',p:'',bg:[22,24,28,.55],ink:[255,255,255,1],go:1}]},()=>null);1")
time.sleep(.8)
is_("Hinweise stehen darunter", t("String(T._chips.length===1&&T._chips[0].mapped)") == "true")
shot("t_hinweis")
x = json.loads(t("const f=T._feld,[x,y]=f.get_transformed_position();JSON.stringify([x+200,y+f.height/2])"))
tap(*x)
is_("Klick öffnet die Suche", bis("String(P?.constructor.name==='Suche'&&!P._gone)"))
time.sleep(1)
shot("t_suche")
taste(*"not")
is_("Treffer erscheinen", bis("String(P._alle.get_n_children()>1)"))
time.sleep(1.2)
shot("t_treffer")
0 and print(t("JSON.stringify([P._e.text,P._alle.get_children().slice(0,6).map(c=>c.text??c.accessible_name??c.get_children?.().map(d=>d.accessible_name))])"))
taste(0xff54)
time.sleep(.6)
shot("t_runter")
taste(0xff1b)
is_("Esc schließt", bis("String(!P)"))
is_("Uhr wieder da", bis("String(!!T._an&&T.layer.opacity===255)"))
taste(*"/")
time.sleep(1)
p = subprocess.Popen(["python3.12", "-c", "import gi;gi.require_version('Gtk','3.0');from gi.repository import Gtk as G;w=G.Window(title='Probe');w.set_default_size(900,700);w.show_all();G.main()"], stderr=subprocess.DEVNULL)
time.sleep(3)
is_("Fenster liegen darüber", t(ORT + "const w=global.get_window_actors().find(q=>q.meta_window.title==='Probe');String(g.indexOf(w)>g.indexOf(T.layer)&&g.indexOf(T.layer)-g.indexOf(a)===1)") == "true")
shot("t_fenster")
p.kill()
ev("Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj.tisch._zeichne=()=>{throw new Error('Probe')};Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj.tisch._uhr.queue_repaint()")
is_("Nach einem Fehler zeigt die Startseite ihre eigene Uhr", bis("String(!T)"))
time.sleep(1.5)
shot("t_fehler")
sys.exit(1 if BAD else 0)
