"""Das Apps-Menü in einer echten GNOME-Sitzung: Startansicht, Suche, Gruppen, Ziehen, Rechtsklick, Marktplatz, Vollbild und die Leistenhöhe.
Aufruf: CHECK=tests/apps_check.py tests/fenster_check.sh <raidpool>"""
from pathlib import Path

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102


def js(x): return e("const P=L._panel;" + x).replace(chr(92), "")  # noqa: E704


def cell(n):
    """Mitte eines Symbols im Menü."""
    return [float(v) for v in js(f"const c=P._cells.find(c=>c.a.n==='{n}').c,[x,y]=c.get_transformed_position();`${{x+c.width/2}},${{y+40}}`").split(",")]


def find(name, root="P._root"):
    return [float(v) for v in js(f"const f=(a)=>a.accessible_name==='{name}'&&a.mapped?a:a.get_children().map(f).find(Boolean),c=f({root}),[x,y]=c.get_transformed_position();`${{x+c.width/2}},${{y+c.height/2}}`").split(",")]


def drag(a, b):
    move(*a)
    time.sleep(.2)
    ev("global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.PRESSED)")
    for i in range(1, 13):
        move(a[0] + (b[0] - a[0]) * i / 12, a[1] + (b[1] - a[1]) * i / 12)
        time.sleep(.03)
    time.sleep(.2)
    shot("a_ziehen")
    ev("global._vp.notify_button(imports.gi.GLib.get_monotonic_time(),1,imports.gi.Clutter.ButtonState.RELEASED)")
    time.sleep(.6)


def names(): return js("JSON.stringify(P._shelf().map(x=>x.l?x.n+':'+x.l.length:x.n))")  # noqa: E704


D = Path(os.environ["XDG_DATA_HOME"])
for n in ("Angebot.txt", "Notizen.txt", "Plan.txt"):
    (D / n).write_text("x")
now = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
(D / "recently-used.xbel").write_text('<?xml version="1.0"?><xbel version="1.0" xmlns:bookmark="http://www.freedesktop.org/standards/desktop-bookmarks" xmlns:mime="http://www.freedesktop.org/standards/shared-mime-info">' + "".join(f'<bookmark href="file://{D}/{n}" added="{now}" modified="{now}" visited="{now}"><info><metadata owner="http://freedesktop.org"><mime:mime-type type="text/plain"/><bookmark:applications><bookmark:application name="x" exec="x" modified="{now}" count="1"/></bookmark:applications></metadata></info></bookmark>' for n in ("Angebot.txt", "Notizen.txt", "Plan.txt")) + "</xbel>")
time.sleep(6)
keys = e("JSON.stringify(L._row.filter(r=>!r.hr).map(r=>r.key))").replace(chr(92), '')
print(keys)
is_("Apps und Marktplatz stecken im Menü", '"apps"' not in keys and '"market"' not in keys and '"programs"' in keys)
is_("Das Symbol heißt Apps", e("L._items.get('programs').e.t") == "Apps")
SRV = [["immich", "Immich", 1], ["plex", "Plex", 1], ["paperless", "Paperless", 1], ["dawarich", "Dawarich", 1], ["collabora", "Collabora", 0]]
ev("const L=Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock,t=L.take.bind(L);L.take=(d,k)=>{if(d.apps){d.apps.srv=" + json.dumps([{"id": "srv:" + a, "n": n, "on": o, "up": 0} for a, n, o in SRV]) + ";d.apps.upd=3;}t(d,k)};L.tell({do:'apps'});1")
dock("programs")
time.sleep(1.5)
print(names())
shot("a_start")
is_("Zuletzt geöffnete Dateien stehen da", js("String(P._docs.length)") == "3")
is_("Server-Apps als eine Gruppe", "Server:4" in names())
tap(*cell("Server"))
time.sleep(.8)
shot("a_server")
is_("Gruppe geht auf", js("String(P._floats.length)") == "1")
move(300, 200)
click()
time.sleep(.4)
is_("Klick daneben schließt nur die Gruppe", js("String(P._floats.length+'|'+!!P._gone)") == "0|false")
n = json.loads(js("JSON.stringify(P._cells.filter(c=>!c.a.l).map(c=>c.a.n))"))
drag(cell(n[0]), cell(n[1]))
print(names())
is_("Aufeinanderlegen ergibt eine Gruppe", "Gruppe:2" in names())
tap(*cell("Gruppe"))
time.sleep(.8)
shot("a_gruppe")
js("P._floats[0].name.text='Alltag';1")
move(300, 200)
click()
time.sleep(.5)
is_("Gruppe umbenannt", "Alltag:2" in names())
last = n[2]
drag(cell(last), [cell("Alltag")[0] - 48, cell("Alltag")[1]])
print(names())
is_("Umsortieren", names().startswith(f'["{last}"'))
tap(*cell(last), b=3)
time.sleep(.7)
shot("a_rechts")
is_("Rechtsklick öffnet das Menü", js("String(P._floats.length)") == "1")
move(300, 200)
click()
time.sleep(.3)
js("P.go('all');1")
time.sleep(.6)
shot("a_alle")
js("P.go('shop');1")
time.sleep(2.5)
shot("a_markt")
is_("Marktplatz liefert Updates und Vorschläge", js("String(L.shop.pc>0&&L.shop.neu.length>0)") == "true")
js("P.go('');P._find.text='vlc';1")
time.sleep(1.5)
shot("a_suche")
is_("Suche findet auch den Marktplatz", js("L.found.q") == "vlc")
js("P._find.text='not';1")
time.sleep(1.5)
print(js("JSON.stringify(L.found).slice(0,300)"))
shot("a_suche2")
js("P._find.text='';1")
time.sleep(.3)
tap(*find("Als Vollbild zeigen"))
time.sleep(1.2)
shot("a_voll")
is_("Vollbild, gemerkt", js("String(P.full&&L.merk.d.full)") == "true")
tap(*cell("Server"))
time.sleep(.8)
shot("a_voll_server")
move(60, 300)
click()
time.sleep(.4)
js("P._find.text='vlc';1")
time.sleep(1)
shot("a_voll_suche")
js("P._find.text='';1")
time.sleep(.3)
move(60, 300)
click()
time.sleep(.6)
is_("Klick auf freie Fläche schließt", js("String(!P)") == "true")
# ---------- Leiste und Statusfeld gleich hoch, auch wenn es eng wird
same = "const [a,b]=[L._hot,L._sBox].map(x=>[x.get_transformed_position()[1],x.height]);JSON.stringify([L._z,a,b])"
is_("Gleich hoch", (lambda v: abs(v[1][0] - v[2][0]) < 2 and abs(v[1][1] - v[2][1]) < 2)(json.loads(e(same))))
ev("const L=Main.extensionManager.lookup('raidpool-shell@raidpool').stateObj._dock;L._scale=1.75;L.place();1")
time.sleep(1)
v = json.loads(e(same))
print(v)
shot("a_eng")
is_("Gleich hoch, wenn es eng ist", v[0] < 1 and abs(v[1][0] - v[2][0]) < 2 and abs(v[1][1] - v[2][1]) < 2)
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
