"""Das echte Fenster (WebKitGTK) mit echter Maus: Seitentasten, Download, Video. Braucht Xvfb, openbox und xdotool.
Aufruf: xvfb-run -s "-screen 0 1500x950x24" python3.12 tests/view_check.py STARTSEITE"""
import json, os, subprocess, sys, tempfile, time  # noqa: E401
from pathlib import Path
R = Path(__file__).resolve().parents[1]
T = Path(tempfile.mkdtemp())
demo = T / "demo"
demo.mkdir()
srv = subprocess.Popen(["python3", str(R / "tests/desk_demo.py")], env={**os.environ, "RPOS_START": sys.argv[1], "RPOS_DEMO_HOME": str(demo), "XDG_RUNTIME_DIR": str(T)}, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
key = srv.stdout.readline().strip()
os.environ.update(HOME=str(demo), XDG_DATA_HOME=str(T / "data"), XDG_RUNTIME_DIR=str(T), XDG_CONFIG_HOME=str(demo / ".config"), WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS="1", WEBKIT_DISABLE_COMPOSITING_MODE="1", GDK_BACKEND="x11")
FILMS = {"Film.mkv": ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "ac3"], "Handy.mkv": ["-c:v", "libx265", "-pix_fmt", "yuv420p", "-x265-params", "log-level=error", "-c:a", "aac"], "Kurz.mp4": ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac"], "Alt.avi": ["-c:v", "mpeg4", "-c:a", "mp3"]}
for name, how in FILMS.items():
    subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=640x360:rate=25", "-f", "lavfi", "-i", "sine=440", "-t", "12", *how, "-y", str(demo / "Videos/Familie" / name)], check=True)
(T / "data/raidpool-os").mkdir(parents=True)
(T / "data/raidpool-os/key").write_text(key)
wm = subprocess.Popen(["openbox"], stderr=subprocess.DEVNULL)
sys.path.insert(0, str(R / "desktop/lib"))
import view  # noqa: E402
from gi.repository import GLib  # noqa: E402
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


FR = "const f=[...document.querySelectorAll('iframe')].find(x=>x.src.includes('/pc/'))?.contentDocument;if(!f)return null;"


def at(expr):
    return (yield from until(FR + f"const e={expr};if(!e)return null;const r=e.getBoundingClientRect(),q=[...document.querySelectorAll('iframe')].find(x=>x.src.includes('/pc/')).getBoundingClientRect();return r.width?[r.x+r.width/2+q.x,r.y+r.height/2+q.y]:null"))


def click(p, *b):
    subprocess.run(["xdotool", "mousemove", str(int(p[0])), str(int(p[1])), *b])


def work():
    yield 1500
    say("Startseite steht", (yield from until("return !!document.querySelector('#dock .ow')")))
    print("     Filter im Browser:", (yield from js("return 'filter' in CanvasRenderingContext2D.prototype")), flush=True)
    yield from js("""window.__t=null;(async()=>{const u=getComputedStyle(document.documentElement).getPropertyValue('--ice').match(/url\\("?(.*?)"?\\)/)[1],i=new Image();i.src=u;await i.decode();
const c=document.createElement('canvas');c.width=i.naturalWidth;c.height=i.naturalHeight;const x=c.getContext('2d');x.drawImage(i,0,0);const w=c.width,d=x.getImageData(0,0,w,c.height).data;let m=0;
for(let k=0;k<d.length-8;k+=4)if((k/4)%w<w-1)m=Math.max(m,Math.abs(d[k+1]-d[k+5]));window.__t=[w,m]})();return 1""")
    fein = yield from until("return window.__t")
    say(f"Unschärfe fein und ohne Kanten {fein}", fein and fein[0] >= 1280 and fein[1] < 16)
    yield 1200
    yield from js("document.querySelector('#dock [data-go=files]').click()")
    row = "[...f.querySelectorAll('.fm-dn')].find(e=>e.textContent.includes('%s')&&e.getBoundingClientRect().height)"
    tree = "[...f.querySelectorAll('.fm-tn *')].filter(e=>e.textContent.trim()==='%s'&&e.getBoundingClientRect().height).pop()"
    # Eine Datei aus dem Dateimanager auf ein Ablagefeld der Startseite ziehen
    p = yield from at(tree % "Dokumente")
    click(p, "click", "1")
    yield 1500
    yield from js("""const l=document.createElement('label');l.id='feld';l.style.cssText='position:fixed;left:560px;top:12px;width:320px;height:70px;background:#234;z-index:99999';l.innerHTML='<input type="file">';document.body.append(l);const i=l.firstChild;i.onchange=async()=>{window.__got=i.files[0].name+': '+await i.files[0].text()};return 1""")
    p = yield from at(row % "Notizen.txt")
    say("Datei zum Ziehen zu sehen", p)
    if p:
        click(p, "mousedown", "1")
        for n in range(1, 16):
            yield 60
            click((p[0] + (720 - p[0]) * n / 15, p[1] + (46 - p[1]) * n / 15))
        yield 500
        subprocess.run(["xdotool", "mouseup", "1"])
        say("Gezogene Datei kommt an", (yield from until("return window.__got", 6)) == "Notizen.txt: Einkaufen")
    yield from js("document.querySelector('#feld').remove();return 1")
    for name in ("Videos", "Familie"):
        p = yield from at((tree if name == "Videos" else row) % name)
        say(f"Ordner {name} zu sehen", p)
        if not p:
            break
        click(p, "click", "--repeat", "2", "--delay", "90", "1")
        yield 1500
    for name in (*FILMS, "Handy.mkv", "Alt.avi"):   # Umwandlungen auch mehrmals nacheinander
        p = yield from at(row % name)
        if not p:
            say(f"{name} zu sehen", p)
            continue
        subprocess.run(["xdotool", "mousemove", "1200", "60"])   # sonst liegt der Hinweistext im Weg
        yield 1200
        click(p, "click", "--repeat", "2", "--delay", "90", "1")
        v = yield from until(FR + "const v=f.querySelector('.fm-viewer:not([hidden]) video');return v&&v.videoWidth&&v.currentTime>1.5?[v.videoWidth,v.duration]:null", 25)
        say(f"{name} läuft im Dateimanager", v)
        if name == "Film.mkv":
            subprocess.run(["import", "-window", "root", "/tmp/view_film.png"])
        yield from js("window.__mark=1;" + FR + "f.querySelector('.fm-viewer [data-a=v-close]')?.click();return 1")
        say("Betrachter wieder zu", (yield from until(FR + "return !!f.querySelector('.fm-viewer[hidden]')")))
        yield 500
    say("Kein fremdes Fenster", (yield from js("const x=new XMLHttpRequest();x.open('GET','/x/os/calls',false);x.send();return !x.responseText.includes('play')")))
    p = yield from at(row % "Garten.mp4")
    say("Video zu sehen", p)
    subprocess.run(["import", "-window", "root", "/tmp/view1.png"])
    if p:
        yield 500
        click(p, "click", "8")
        yield 1200
        say("Maustaste Zurück", (yield from until(FR + f"return !({row % 'Garten.mp4'})&&!!({row % 'Familie'})", 4)))
        click(p, "click", "9")
        yield 1200
        say("Maustaste Vor", (yield from until(FR + f"return !!({row % 'Garten.mp4'})", 4)))
        yield from js("const a=document.createElement('a');" + "window.__mark=1;return 1")
        p = yield from at(row % "Garten.mp4")
        click(p, "click", "3")
        yield 700
        q = yield from at("[...f.querySelectorAll('button,a,li,div')].filter(e=>e.children.length<3&&/^\\s*(Herunterladen|Download)\\s*$/.test(e.textContent)&&e.getBoundingClientRect().height).pop()")
        say("Menü mit Herunterladen", q)
        subprocess.run(["import", "-window", "root", "/tmp/view2.png"])
        if q:
            click(q, "click", "1")
            end = time.time() + 8
            f = demo / "Downloads/Garten.mp4"
            while time.time() < end and not (f.exists() and f.stat().st_size == 90000):
                yield 200
            say("Datei liegt in Downloads", f.exists() and f.stat().st_size == 90000)
            yield 600
            say("Download gemeldet", view.LOADS.exists() and json.loads(view.LOADS.read_text())[-1]["state"] == "done")
            say("Seite nicht neu geladen", (yield from js("return window.__mark||0")) == 1)
            yield 2500
            yield from js("document.querySelector('#oss').click()")
            yield 700
            subprocess.run(["import", "-window", "root", "/tmp/view3.png"])
    import http.server
    import threading

    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.end_headers()
            self.wfile.write(b"<h1>Fremd</h1>")

        def log_message(self, *_):
            pass
    h = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=h.serve_forever, daemon=True).start()
    fremd = f"http://127.0.0.1:{h.server_port}/search?q=wetter"
    yield from js(f"window.__mark=2;location.href='{fremd}';return 1")
    yield 2500
    say("Fremde Seite geht an den Browser", OUT == [fremd])
    say("Schreibtisch bleibt stehen", app.view.get_uri().startswith(view.URL) and (yield from js("return window.__mark")) == 2)
    # Ruhezustand: Danach wird die Ansicht erneuert, außer es steht gerade Text in einem Feld
    yield from js("window.alt = 1; const t = document.createElement('textarea'); t.id = 'probe'; document.body.append(t); t.value = 'halber Satz'; return 1")
    app.alive(app.view, True)
    yield 4000
    say("Angefangener Text übersteht das Aufwachen", (yield from js("return [window.alt ?? 0, document.querySelector('#probe')?.value ?? '']")) == [1, "halber Satz"])
    yield from js("document.querySelector('#probe').remove(); return 1")
    app.alive(app.view, True)
    yield 9000
    say("Nach dem Aufwachen ist die Ansicht frisch geladen", (yield from js("return [window.alt ?? 0, !!document.querySelector('#dock')]")) == [0, True])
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
