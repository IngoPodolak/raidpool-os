#!/usr/bin/env python3
"""Fenster der Startseite. Größe und Lage bestimmt die Erweiterung raidpool-shell."""
import json
import os
import re
import secrets
import sys
import time
from pathlib import Path

import gi

sys.path.insert(0, str(Path(__file__).resolve().parent))
from start import start  # noqa: E402

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.require_version("Soup", "3.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Soup, WebKit2  # noqa: E402


def codecs():
    """YouTube liefert am liebsten AV1 oder VP9. Kann die Grafik das nicht selbst, rechnet der Prozessor, dann ruckelt das Bild und läuft dem Ton
    hinterher. Darum bekommt YouTube nur genannt, was dieses Gerät in Hardware kann. H.264 bleibt immer, das schafft auch der Prozessor."""
    try:
        gi.require_version("Gst", "1.0")
        from gi.repository import Gst
        Gst.init(None)
        have = lambda *l: any(Gst.ElementFactory.find(x) for x in l)  # noqa: E731
        no = [n for n, ok in (("av01", have("vaav1dec", "nvav1dec")), ("vp0?9|vp8", have("vavp9dec", "nvvp9dec", "vaapivp9dec"))) if not ok]
    except (ImportError, ValueError):
        no = ["av01", "vp0?9|vp8"]
    if not no:
        return ""
    return "(()=>{const no=/%s/i,M=window.MediaSource||window.ManagedMediaSource;for(const m of new Set([window.MediaSource,window.ManagedMediaSource]))if(m){const f=m.isTypeSupported.bind(m);m.isTypeSupported=t=>!no.test(t)&&f(t)}" \
        "const c=navigator.mediaCapabilities;if(c){const d=c.decodingInfo.bind(c);c.decodingInfo=o=>no.test(o?.video?.contentType||'')?Promise.resolve({supported:false,smooth:false,powerEfficient:false}):d(o)}" \
        "const p=HTMLMediaElement.prototype,q=p.canPlayType;p.canPlayType=function(t){return no.test(t)?'':q.call(this,t)}})()" % "|".join(no)


# Die Startseite hat eine eigene Bedienung. Der Player blendet trotzdem bei jedem Sprung für Sekunden sein großes Pausezeichen ins Bild.
# Nur dieses Zeichen entfällt, und nur im Player ohne eigene Bedienung. Werbung, Hinweise und Rückfragen bleiben unberührt
RUHIG = """if(top!==self&&/^\\/embed\\//.test(location.pathname)&&/[?&]controls=0(&|$)/.test(location.search)){const s=document.createElement('style');s.textContent='.player-control-play-pause-icon{opacity:0!important}';(document.head||document.documentElement).append(s)}"""
WAHL = Path(__file__).resolve().parent.parent / "web/wahl.js"
TUBE = ["https://www.youtube.com/*", "https://www.youtube-nocookie.com/*"]
ANMELDEN = "https://accounts.google.com/ServiceLogin?service=youtube&hl=de&continue=https%3A%2F%2Fwww.youtube.com%2F"
os.environ.setdefault("GST_PLUGIN_FEATURE_RANK", ",".join(f"{x}:300" for x in ("vah264dec", "vah265dec", "vavp9dec", "vaav1dec")))   # Grafik vor Prozessor
# WebKit zeichnet sonst im Takt des Bildschirms. Schaltet der sich ab, bleibt die Seite auch nach dem Aufwecken stehen
os.environ.setdefault("WEBKIT_FORCE_VBLANK_TIMER", "1")
CODECS = codecs()
# Zeichnet die Seite noch? „leer“: ein gemaltes Quadrat kommt leer zurück. „text“: Der Benutzer schreibt gerade etwas
ALIVE = """await new Promise((y)=>requestAnimationFrame(()=>requestAnimationFrame(y)));
const c=document.createElement("canvas");c.width=c.height=600;const g=c.getContext("2d");g.fillStyle="#f00";g.fillRect(0,0,600,600);
if(g.getImageData(300,300,1,1).data[0]<200)return "leer";
const all=(d)=>[...d.querySelectorAll("textarea,input,[contenteditable]")].concat(...[...d.querySelectorAll("iframe")].map((f)=>{try{return f.contentDocument?all(f.contentDocument):[]}catch{return []}}));
return all(document).some((e)=>e.isContentEditable?e.textContent.trim():!["checkbox","radio","range","color","hidden","button","submit"].includes(e.type)&&e.value&&e.value!==e.defaultValue)?"text":"gut";"""
URL = os.environ.get("RPOS_URL", "http://localhost:8790/")
HOME = Path(GLib.get_user_data_dir()) / "raidpool-os"
LOADS = Path(GLib.get_user_runtime_dir()) / "raidpool-downloads.json"
# Zurück und Vor an der Maus: WebKit reicht diese Tasten nicht weiter. Also bekommt die Stelle unter dem Zeiger sie von hier, auch in eingebetteten Seiten
SIDE = """((x,y,n)=>{let d=document,e;for(;;){e=d.elementFromPoint(x,y);if(!e||e.tagName!=="IFRAME")break;let k;try{k=e.contentDocument}catch{}if(!k)break;
const r=e.getBoundingClientRect();x-=r.left;y-=r.top;d=k}if(!e)return;const w=e.ownerDocument.defaultView;
for(const t of["mousedown","mouseup"])e.dispatchEvent(new w.MouseEvent(t,{bubbles:true,cancelable:true,composed:true,view:w,button:n,buttons:t==="mousedown"?(n===3?8:16):0,clientX:x,clientY:y}))})(%d,%d,%d)"""


class View(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.raidpool.Start", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        if self.get_windows():
            return
        data = WebKit2.WebsiteDataManager(base_data_directory=str(HOME / "web"), base_cache_directory=str(Path(GLib.get_user_cache_dir()) / "raidpool-os"))
        ctx = WebKit2.WebContext.new_with_website_data_manager(data)
        ctx.connect("download-started", self.download)
        jar = ctx.get_cookie_manager()
        jar.set_persistent_storage(str(HOME / "web-cookies.sqlite"), WebKit2.CookiePersistentStorage.SQLITE)
        # Der Player von YouTube steckt als fremder Rahmen in der Startseite. Sein Konto, und damit Premium, gilt dort nur mit Cookies für eingebettete Seiten
        jar.set_accept_policy(WebKit2.CookieAcceptPolicy.ALWAYS)
        self.ctx, self.kids, self.spare = ctx, {}, None
        self.token = secrets.token_hex(16)   # eingebettete Seiten dürfen keine Fenster schieben, nur die Startseite selbst kennt das Kennwort
        Gio.bus_get(Gio.BusType.SESSION, None, self.bus)
        self.view = v = self.page("", self.order)
        v.set_background_color(Gdk.RGBA(0.043, 0.059, 0.094, 1))
        v.connect("load-changed", self.fresh_kids)
        w = Gtk.ApplicationWindow(application=self, title="RAIDPool", decorated=False)
        w.set_wmclass("raidpool-start", "raidpool-start")
        css = Gtk.CssProvider()   # sonst blitzt das leere Fenster weiß auf
        css.load_from_data(b"window{background:#0b0f18}")
        w.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        g = Gdk.Display.get_default().get_monitor(0).get_geometry()
        w.set_default_size(g.width, g.height)
        w.connect("delete-event", lambda *_: True)   # der Schreibtisch lässt sich nicht schließen
        self.size = self.fresh = None

        def sized(_w, a):   # nach jeder neuen Größe einmal ganz neu zeichnen, sonst bleibt ein Teil schwarz
            if self.size == (a.width, a.height):
                return
            self.size = (a.width, a.height)
            if self.fresh:
                GLib.source_remove(self.fresh)
            self.fresh = GLib.timeout_add(450, redraw)

        def redraw():
            self.fresh = None
            v.queue_draw()
            v.evaluate_javascript("(b=>{b.style.outline='1px solid transparent';b.style.transform='translateZ(0)';requestAnimationFrame(()=>requestAnimationFrame(()=>{b.style.outline=b.style.transform=''}))})(document.getElementById('wp')||document.body)", -1, None, None, None, None)
            return False
        w.connect("size-allocate", sized)
        w.get_screen().connect("monitors-changed", lambda *_: self.wake())
        try:
            self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
            self.bus.signal_subscribe("org.freedesktop.login1", "org.freedesktop.login1.Manager", "PrepareForSleep", "/org/freedesktop/login1", None, Gio.DBusSignalFlags.NONE, self.slept)
        except GLib.Error as e:
            print("Ruhezustand wird nicht gemeldet:", e.message, flush=True)
        w.add(v)
        w.show_all()
        todo = [("rpos", HOME / "key", False), ("rps", HOME / "first-cookie", True)]

        def cookie(*_):
            while todo:
                name, path, once = todo.pop()
                if not path.exists():
                    continue
                c = Soup.Cookie.new(name, path.read_text().strip(), "localhost", "/", 90 * 86400)
                c.set_http_only(True)
                c.set_same_site_policy(Soup.SameSitePolicy.STRICT if name == "rpos" else Soup.SameSitePolicy.LAX)
                if once:
                    path.unlink()
                return jar.add_cookie(c, None, cookie)
            v.load_uri(URL)
        cookie()

    def page(self, script, order):
        """Eine Ansicht mit allem, was die Startseite braucht. script läuft vor der Seite."""
        ucm = WebKit2.UserContentManager()
        ucm.add_script(WebKit2.UserScript.new(f"window.__rp='{self.token}';window.rpKann=1;{script}", WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserScriptInjectionTime.START, None, None))
        if CODECS:
            ucm.add_script(WebKit2.UserScript.new(CODECS, WebKit2.UserContentInjectedFrames.ALL_FRAMES, WebKit2.UserScriptInjectionTime.START, TUBE, None))
        ucm.add_script(WebKit2.UserScript.new(RUHIG, WebKit2.UserContentInjectedFrames.ALL_FRAMES, WebKit2.UserScriptInjectionTime.END, TUBE, None))
        if WAHL.is_file():   # Auswahlfelder wie im übrigen System, auch in eingebetteten Apps
            ucm.add_script(WebKit2.UserScript.new(WAHL.read_text(), WebKit2.UserContentInjectedFrames.ALL_FRAMES, WebKit2.UserScriptInjectionTime.START, None, TUBE))
        ucm.connect("script-message-received::fenster", order)
        ucm.register_script_message_handler("fenster")
        # Ohne diese Regel lässt WebKit nur stumme Videos von selbst laufen: YouTube startet dann nicht und steht nach jedem Sprung auf Pause
        loud = WebKit2.WebsitePolicies(autoplay=WebKit2.AutoplayPolicy.ALLOW)
        v = WebKit2.WebView(web_context=self.ctx, user_content_manager=ucm, website_policies=loud)
        s = v.get_settings()
        s.set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.ALWAYS)
        s.set_enable_developer_extras("--debug" in sys.argv)
        s.set_media_playback_requires_user_gesture(False)
        s.set_enable_back_forward_navigation_gestures(False)
        v.connect("button-press-event", self.side)
        v.connect("decide-policy", self.policy)
        v.connect("create", self.popup)
        v.connect("load-failed", self.again)
        v.connect("load-changed", self.leave)
        v.connect("web-process-terminated", self.reborn)
        v.connect("context-menu", lambda *_: "--debug" not in sys.argv)
        return v

    # ---------- Eigene Programme als echte Fenster. Eines steht fertig geladen bereit, damit das nächste sofort da ist
    def kid(self):
        k = type("Kid", (), {})()
        k.key, k.ready, k.todo, k.now, k.press = "", False, [], None, None
        k.view = v = self.page("window.rpFenster='';", lambda _m, r: self.from_kid(k, r))
        v.set_background_color(Gdk.RGBA(0, 0, 0, 0))
        k.win = w = Gtk.ApplicationWindow(application=self, title="RAIDPool", decorated=False)
        w.set_wmclass("raidpool-start", "raidpool-start")
        if vis := w.get_screen().get_rgba_visual():
            w.set_visual(vis)
        w.set_app_paintable(True)
        css = Gtk.CssProvider()
        css.load_from_data(b"window,decoration{background:transparent;box-shadow:none;border:none;margin:0}")
        w.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        w.set_default_size(1200, 760)
        w.add(v)
        v.connect("notify::title", lambda *_: w.set_title(v.get_title() or "RAIDPool"))
        w.connect("destroy", lambda *_: self.gone(k))
        v.load_uri(URL)
        v.show()
        return k

    def reserve(self):
        if not self.spare:
            self.spare = self.kid()
        return False

    def tell(self, view, d):
        text = json.dumps(d).replace("\u2028", " ").replace("\u2029", " ").replace("<", "\\u003c")
        view.evaluate_javascript(f"window.rpWin?.({text})", -1, None, None, None, None)

    def to_kid(self, k, d):
        self.tell(k.view, d) if k.ready else k.todo.append(d)

    def open_kid(self, d):
        key = str(d["key"])
        if k := self.kids.get(key):
            self.to_kid(k, {"k": "arg", "id": d["id"], "arg": d.get("arg")})
            k.win.present()
            return
        k, self.spare = self.spare or self.kid(), None
        k.key, k.now = key, {"k": "be", "id": d["id"], "arg": d.get("arg")}
        self.kids[key] = k
        k.win.set_title(str(d.get("name") or "RAIDPool"))
        self.shell({"own": {"path": f"{self.get_dbus_object_path()}/window/{k.win.get_id()}", "key": key, "id": d["id"], "r": d.get("r")}})
        if r := d.get("r"):
            k.win.resize(max(200, int(r[2])), max(160, int(r[3])))
        self.to_kid(k, k.now)
        k.win.show_all()
        k.win.present()
        GLib.timeout_add(1800, self.reserve)

    def gone(self, k):
        if self.kids.get(k.key) is k:
            del self.kids[k.key]
        if self.spare is k:
            self.spare = None

    waking = 0

    def wake(self):
        """Bildschirm ging aus, an oder wurde gewechselt: Zeichnet jede Ansicht noch? Wenn nicht, wird sie neu geladen."""
        if self.waking:
            GLib.source_remove(self.waking)

        def look():
            self.waking = 0
            if Gdk.Display.get_default().get_n_monitors() > 0:
                for v in [self.view, *(k.view for k in self.kids.values())]:
                    self.alive(v)
            return False
        self.waking = GLib.timeout_add(3000, look)

    def slept(self, _c, _s, _p, _i, _n, args):
        """Aus dem Ruhezustand zurück: Was in der Grafikkarte lag, kann verloren sein. Dann fehlen Schrift und Symbole, obwohl die Seite sonst läuft."""
        if not args.unpack()[0]:
            GLib.timeout_add(2000, lambda: [self.alive(v, True) for v in self.views()] and False)

    def views(self):
        return [self.view, *(k.view for k in self.kids.values()), *([self.spare.view] if self.spare else [])]

    def alive(self, v, slept=False):
        """Zeichnet die Ansicht noch? Nach dem Ruhezustand wird sie immer erneuert, außer es steht gerade Text in einem Feld, der sonst weg wäre."""
        seen = []

        def done(_v, r):
            try:
                seen.append(v.call_async_javascript_function_finish(r).to_string())
            except GLib.Error:
                pass

        def check():
            if not seen or seen[0] == "leer" or (slept and seen[0] != "text"):
                print("Ansicht nach dem Aufwachen erneuert:", seen[0] if seen else "steht still", flush=True)
                v.terminate_web_process()   # meldet sich gleich über reborn
            return False
        v.queue_draw()
        v.call_async_javascript_function(ALIVE, -1, None, None, None, None, done)
        GLib.timeout_add(1500 if slept else 6000, check)

    def reborn(self, v, *_):
        """Der Prozess hinter einer Ansicht ist weg. Sie lädt neu und bekommt danach wieder denselben Inhalt."""
        for k in [*self.kids.values(), *([self.spare] if self.spare else [])]:
            if k.view is v:
                k.ready, k.todo = False, [k.now] if k.now else []
        v.load_uri(URL)

    def fresh_kids(self, _v, event):
        """Lädt die Startseite neu, etwa nach einem Update, dann auch ihre Fenster."""
        if event != WebKit2.LoadEvent.FINISHED:
            return
        if not getattr(self, "began", False):
            self.began = True
            GLib.timeout_add(6000, self.reserve)
            return
        for k in [*self.kids.values(), *([self.spare] if self.spare else [])]:
            k.ready, k.todo = False, [k.now] if k.now else []
            k.view.load_uri(URL)

    def from_kid(self, k, r):
        d = self.read(r, k.view)
        if not d:
            return
        if "main" in d:
            d["main"]["key"] = k.key
            self.tell(self.view, d["main"])
        elif "all" in d:
            self.spread(d["all"], k.view)
        elif "yt" in d:
            self.tube(str(d["yt"]))
        elif d.get("me") == "ready":
            k.ready = True
            for x in k.todo:
                self.tell(k.view, x)
            k.todo = []
        elif d.get("me") == "close":
            k.win.destroy()
        elif d.get("me") == "min":
            k.win.iconify()
        elif d.get("me") in ("move", "size"):
            seat = Gdk.Display.get_default().get_default_seat().get_pointer()
            _s, x, y = seat.get_position()
            if d["me"] == "move":
                k.win.begin_move_drag(1, x, y, Gtk.get_current_event_time() or self.stamp)
            else:
                e = {"n": "NORTH", "s": "SOUTH", "e": "EAST", "w": "WEST", "ne": "NORTH_EAST", "nw": "NORTH_WEST", "se": "SOUTH_EAST", "sw": "SOUTH_WEST"}.get(d.get("edge"))
                if e:
                    k.win.begin_resize_drag(getattr(Gdk.WindowEdge, e), 1, x, y, self.stamp)

    stamp = 0

    def spread(self, d, but):
        for v in [self.view, *[k.view for k in self.kids.values()], *([self.spare.view] if self.spare else [])]:
            if v is not but:
                self.tell(v, d)

    def shell(self, d):
        if self.con:
            self.con.call("org.raidpool.Shell", "/org/raidpool/Shell", "org.raidpool.Shell", "Do", GLib.Variant("(s)", (json.dumps(d),)), None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None, None)

    def read(self, r, view):
        try:
            d = json.loads(r.get_js_value().to_string())
        except ValueError:
            return None
        return d if isinstance(d, dict) and d.pop("token", "") == self.token and (view.get_uri() or "").startswith(URL) else None

    def bus(self, _o, r):
        self.con = Gio.bus_get_finish(r)
        self.con.signal_subscribe("org.raidpool.Shell", "org.raidpool.Shell", "Say", "/org/raidpool/Shell", None, Gio.DBusSignalFlags.NONE, self.said)

    def said(self, _c, _s, _p, _i, _n, args):
        """Nachricht vom Schreibtisch, etwa: Ein Programmfenster wird gezogen."""
        text = args.unpack()[0].replace("\u2028", " ").replace("\u2029", " ")
        self.view.evaluate_javascript(f"window.rpWin?.({text})", -1, None, None, None, None)

    def order(self, _m, r):
        """Auftrag der Startseite, etwa: Dieses Programmfenster gehört in die linke Hälfte."""
        d = self.read(r, self.view)
        if not d:
            return
        if "open" in d:
            self.open_kid(d["open"])
        elif "tell" in d:
            if k := self.kids.get(d["tell"].get("key")):
                self.to_kid(k, d["tell"]["d"])
        elif "all" in d:
            self.spread(d["all"], self.view)
        elif "yt" in d:
            self.tube(str(d["yt"]))
        else:
            self.shell(d)

    # ---------- YouTube: Das Konto für den Player. Die Startseite selbst sieht weder Passwort noch Cookies
    anm = None

    def konto(self, f):
        """f bekommt True, wenn der Player in diesem Fenster angemeldet ist."""
        def da(jar, r):
            try:
                n = {c.get_name() for c in jar.get_cookies_finish(r)}
            except GLib.Error:
                n = set()
            f("LOGIN_INFO" in n and bool(n & {"SAPISID", "__Secure-3PAPISID"}))
        self.ctx.get_cookie_manager().get_cookies("https://www.youtube.com", None, da)

    def tube(self, was):
        if was == "stand":
            self.konto(lambda an: self.spread({"k": "yt", "an": an}, None))
        elif was == "anmelden":
            self.anmelden()
        elif was == "abmelden":
            jar = self.ctx.get_cookie_manager()
            for u in ("https://www.youtube.com", "https://accounts.google.com", "https://www.google.com", "https://www.google.de"):
                jar.get_cookies(u, None, lambda j, r: [j.delete_cookie(c, None, None) for c in j.get_cookies_finish(r)])
            GLib.timeout_add(900, lambda: self.tube("stand") and False)

    def anmelden(self):
        """Anmeldung bei Google in einem schlichten Fenster mit sichtbarer Adresse. Es läuft nichts Eigenes darin mit."""
        if self.anm:
            return self.anm.present()
        v = WebKit2.WebView(web_context=self.ctx)
        self.anm = w = Gtk.ApplicationWindow(application=self, title="Bei YouTube anmelden")
        k = Gtk.HeaderBar(title="Bei YouTube anmelden", show_close_button=True)
        w.set_titlebar(k)
        w.set_wmclass("raidpool-anmelden", "raidpool-anmelden")
        w.set_default_size(560, 760)
        b = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        hin = Gtk.Label(label="", wrap=True, margin=16, no_show_all=True)
        b.pack_start(hin, False, False, 0)
        b.pack_start(v, True, True, 0)
        w.add(b)

        def fertig(an):
            if an and self.anm is w:
                self.spread({"k": "yt", "an": True, "neu": True}, None)
                w.destroy()

        def lief(_v, e):
            u = v.get_uri() or ""
            k.set_subtitle("/".join(u.split("/")[:3]))
            if "/signin/rejected" in u:
                hin.set_text("Google lässt die Anmeldung in diesem Fenster gerade nicht zu. Es liegt nicht an deinem Passwort. Videos laufen trotzdem, nur mit Wartezeit am Anfang.")
                hin.show()
            if e == WebKit2.LoadEvent.FINISHED and u.startswith("https://www.youtube.com/"):
                self.konto(fertig)

        def weg(*_):
            self.anm = None
        v.connect("load-changed", lief)
        w.connect("destroy", weg)
        v.load_uri(ANMELDEN)
        w.show_all()
        w.present()

    con = None

    def side(self, v, e):
        self.stamp = e.time
        if e.button not in (8, 9):
            return False
        if e.type == Gdk.EventType.BUTTON_PRESS:
            z = v.get_zoom_level()
            v.evaluate_javascript(SIDE % (e.x / z, e.y / z, e.button - 5), -1, None, None, None, None)
        return True

    def download(self, _ctx, d):
        """Nach „Downloads“ speichern. Den Stand zeigt das Statusmenü der Startseite."""
        me = {"id": int(time.time() * 1000) % 10**12, "name": "", "file": "", "pct": 0, "size": 0, "state": "run"}
        stop = LOADS.with_name(f"raidpool-stop-{me['id']}")

        def show():
            tmp = LOADS.with_suffix(".tmp")
            tmp.write_text(json.dumps(self.loads[-8:]))
            tmp.replace(LOADS)

        def name(d, hint):
            folder = Path(GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD) or Path.home() / "Downloads")
            folder.mkdir(parents=True, exist_ok=True)
            hint = re.sub(r"[/\x00-\x1f]", "_", hint or "Download").strip(". ")[:180] or "Download"
            f, n = folder / hint, 1
            while f.exists():
                f, n = folder / f"{Path(hint).stem} ({n}){Path(hint).suffix}", n + 1
            me.update(name=f.name, file=str(f))
            self.loads.append(me)
            show()
            d.set_destination(f.as_uri() if WebKit2.get_minor_version() < 40 else str(f))
            return True

        def step(d, _n):
            if stop.exists():
                stop.unlink()
                d.cancel()
                return
            r, p = d.get_response(), int(d.get_estimated_progress() * 100)
            if p != me["pct"] or not me["size"]:
                me.update(pct=p, size=r.get_content_length() if r else 0)
                show()

        def end(state):
            if me["state"] != "run":
                return
            me.update(state=state, pct=100 if state == "done" else me["pct"])
            stop.unlink(missing_ok=True)
            show()

        def bad(_d, e):
            end("stop" if e.matches(WebKit2.DownloadError.quark(), WebKit2.DownloadError.CANCELLED_BY_USER) else "bad")
        d.connect("decide-destination", name)
        d.connect("received-data", step)
        d.connect("failed", bad)
        d.connect("finished", lambda *_: end("done"))

    def again(self, v, _e, uri, err):
        if err.matches(WebKit2.PolicyError.quark(), WebKit2.PolicyError.FRAME_LOAD_INTERRUPTED_BY_POLICY_CHANGE):   # wurde ein Download
            return True
        if uri.startswith(URL):   # der Dienst braucht nach der Anmeldung einen Moment
            GLib.timeout_add(700, lambda: v.load_uri(URL) and False)
            return True
        return False

    loads = []

    def outside(self, uri):
        if not uri.startswith(("http://", "https://", "mailto:")):
            return
        a = Gio.AppInfo.get_default_for_uri_scheme("https")
        if a and a.get_id() == "google-chrome.desktop" and not uri.startswith("mailto:"):   # eigenes Fenster, sonst landet die Seite unbemerkt in einem offenen
            start("google-chrome-stable", "--new-window", uri)
        else:
            Gio.AppInfo.launch_default_for_uri_async(uri, None, None, None)

    def ours(self, uri):
        """Seiten, die im Schreibtisch selbst stehen dürfen: die Startseite und die Anmeldung bei Home Assistant."""
        if uri.startswith((URL, "about:", "blob:")):
            return True
        ha = []
        for f in (Path("/etc/raidpool-os/config.json"), HOME / "own.json"):
            try:
                ha.append(json.loads(f.read_text()).get("ha", ""))
            except (OSError, ValueError):
                pass
        return any(x and uri.startswith(x + "/auth/") for x in ha)

    def leave(self, v, event):
        """Sicherheitsnetz: Steht doch einmal eine fremde Seite da, kommt die Startseite zurück."""
        uri = v.get_uri() or ""
        if event == WebKit2.LoadEvent.COMMITTED and uri and not self.ours(uri):
            self.outside(uri)
            GLib.idle_add(lambda: v.load_uri(URL) and False)

    def policy(self, v, d, kind):
        if kind == WebKit2.PolicyDecisionType.RESPONSE:
            uri = d.get_request().get_uri()
            if d.is_main_frame_main_resource() and not self.ours(uri):   # etwa die Google-Suche: ab in den Browser, der Schreibtisch bleibt stehen
                d.ignore()
                self.outside(uri)
                return True
            h = d.get_response().get_http_headers()
            if (h and (h.get_one("Content-Disposition") or "").lower().startswith("attachment")) or not d.is_mime_type_supported():
                d.download()
                return True
            return False
        if kind != WebKit2.PolicyDecisionType.NAVIGATION_ACTION:
            return False
        a = d.get_navigation_action()
        uri = a.get_request().get_uri()
        # Fremde Seiten gehören in den Browser. Eingebettete Rahmen bleiben, wo sie sind
        if a.is_user_gesture() and not uri.startswith((URL, "about:", "blob:", "data:")) and not d.get_frame_name() and v.get_uri() and a.get_navigation_type() == WebKit2.NavigationType.LINK_CLICKED:
            d.ignore()
            self.outside(uri)
            return True
        return False

    def popup(self, _v, a):
        self.outside(a.get_request().get_uri())
        return None


if __name__ == "__main__":
    GLib.set_prgname("raidpool-start")
    View().run([sys.argv[0]])
