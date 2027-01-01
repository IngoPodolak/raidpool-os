"""YouTube im echten Fenster (WebKitGTK): Ladeanzeige, Anmeldung, Abmeldung. Der Player selbst ist nachgestellt.
Aufruf: xvfb-run -s "-screen 0 1500x950x24" python3.12 tests/tube_check.py STARTSEITE [BILDER]"""
import json, os, subprocess, sys, tempfile, time  # noqa: E401
from pathlib import Path
R = Path(__file__).resolve().parents[1]
T = Path(tempfile.mkdtemp())
demo = T / "demo"
demo.mkdir()
srv = subprocess.Popen(["python3", str(R / "tests/desk_demo.py")], env={**os.environ, "RPOS_START": sys.argv[1], "RPOS_DEMO_HOME": str(demo), "XDG_RUNTIME_DIR": str(T)}, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
key = srv.stdout.readline().strip()
os.environ.update(HOME=str(demo), XDG_DATA_HOME=str(T / "data"), XDG_RUNTIME_DIR=str(T), XDG_CONFIG_HOME=str(demo / ".config"), WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS="1", WEBKIT_DISABLE_COMPOSITING_MODE="1", GDK_BACKEND="x11")
(T / "data/raidpool-os").mkdir(parents=True)
(T / "data/raidpool-os/key").write_text(key)
time.sleep(4)
wm = subprocess.Popen(["openbox"], stderr=subprocess.DEVNULL)
sys.path.insert(0, str(R / "desktop/lib"))
import view  # noqa: E402
from gi.repository import GLib, Soup  # noqa: E402
app, ok, OUT = view.View(), True, []
app.outside = OUT.append


def js(code):
    box = []
    app.view.evaluate_javascript(f"JSON.stringify((()=>{{{code}}})()??null)", -1, None, None, None, lambda v, r: box.append(v.evaluate_javascript_finish(r).to_string()))
    end = time.time() + 5
    while not box and time.time() < end:
        yield 20
    return json.loads(box[0]) if box else None


def until(code, sec=12):
    end = time.time() + sec
    while time.time() < end:
        if v := (yield from js(code)):
            return v
        yield 250
    return None


def say(t, v):
    global ok
    ok = ok and bool(v)
    print("ok  " if v else "FEHL", t, "" if v else repr(v), flush=True)


PL = """const f=document.querySelector('.yt-f iframe');if(!f)return null;const H=new URL(f.src).origin;window.sag=(i)=>dispatchEvent(new MessageEvent('message',{origin:H,source:f.contentWindow,data:JSON.stringify({event:'infoDelivery',info:i})}));return f.src;"""
CV = "const c=document.querySelector('.yt-cv');return c&&{zu:!c.hidden,w:!!c.querySelector('.yt-w>i'),b:!!c.querySelector('[data-a=ytpc]')}"


def cookie(n):
    c = Soup.Cookie.new(n, "x", ".youtube.com", "/", 3600)
    c.set_secure(True)
    app.ctx.get_cookie_manager().add_cookie(c, None, None)


def bild(n):
    if len(sys.argv) > 2:
        subprocess.run(["import", "-window", "root", f"{sys.argv[2]}/{n}.png"])


def work():
    yield 3000
    say("Startseite steht", (yield from until("return !!document.querySelector('#dock')", 40)))
    say("YouTube offen", (yield from until("if(!window.auf){window.auf=1;Promise.all([import('/js/shell.js'),import('/js/core.js')]).then(([m,c])=>{c.ha.me.in=true;m.open('youtube',null,{v:'aaaaaaaaaaa'})}).catch(e=>window.fehl=String(e.stack||e))}" + PL, 20)))
    say("Stand bekannt: nicht angemeldet", (yield from until("return !!document.querySelector('[data-a=ytpc]')")))
    yield from js("sag({playerState:-1,currentTime:0,duration:60});return 1")
    yield 300
    x = yield from js(CV)
    say("Werbung wird nicht verdeckt", x and not x["w"])
    yield from js("sag({playerState:3,currentTime:0});return 1")
    yield 400
    x = yield from js(CV)
    say("Beim Laden: Vorschaubild mit Kreis", x and x["zu"] and x["w"] and not x["b"])
    yield 4500
    yield from js("sag({playerState:3,currentTime:0});return 1")
    yield 1500
    x = yield from js(CV)
    say("Dauert es, kommt das Angebot zur Anmeldung", x and x["zu"] and x["w"] and x["b"])
    bild("laden")
    yield from js("document.querySelector('.yt-w [data-a=ytpc]').click();return 1")
    yield 1500
    say("Anmeldefenster offen", app.anm and (app.anm.get_title() == "Bei YouTube anmelden"))
    bild("anmelden")
    for i in range(1, 9):
        yield from js(f"sag({{playerState:1,currentTime:{i / 4}}});return 1")
        yield 250
    x = yield from js(CV)
    say("Läuft das Video, ist nichts davor", x and not x["w"])
    yield from js("sag({playerState:3,currentTime:30});return 1")
    yield 300
    x = yield from js(CV)
    say("Nach einem Sprung kommt das Vorschaubild nicht wieder", x and not x["w"])
    cookie("LOGIN_INFO")
    cookie("SAPISID")
    yield 500
    alt = yield from js("const f=document.querySelector('.yt-f iframe');f.alt1=1;return 1")
    app.konto(lambda an: an and app.spread({"k": "yt", "an": True, "neu": True}, None))
    say("Nach der Anmeldung lädt der Player neu", alt and (yield from until("const f=document.querySelector('.yt-f iframe');return f&&!f.alt1")))
    say("Menü zeigt: angemeldet", (yield from until("return [...document.querySelectorAll('.li[data-a=ytpc]')].some(x=>x.textContent.includes('Player angemeldet'))")))
    app.tube("abmelden")
    say("Abmelden wirkt", (yield from until("return [...document.querySelectorAll('.li[data-a=ytpc]')].some(x=>x.textContent.includes('Player anmelden'))")))
    app.quit()


gen = work()


def tick():
    try:
        GLib.timeout_add(next(gen), tick)
    except StopIteration:
        app.quit()
    except Exception as e:
        say(repr(e), 0)
        app.quit()
    return False


GLib.timeout_add(500, tick)
GLib.timeout_add_seconds(150, lambda: (say("Zeit", 0), app.quit()) and False)
try:
    app.run([])
finally:
    srv.kill()
    wm.kill()
sys.exit(0 if ok else 1)
