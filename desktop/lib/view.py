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
        ucm = WebKit2.UserContentManager()
        self.token = secrets.token_hex(16)   # eingebettete Seiten dürfen keine Fenster schieben, nur die Startseite selbst kennt das Kennwort
        ucm.add_script(WebKit2.UserScript.new(f"window.__rp='{self.token}'", WebKit2.UserContentInjectedFrames.TOP_FRAME, WebKit2.UserScriptInjectionTime.START, None, None))
        ucm.connect("script-message-received::fenster", self.order)
        ucm.register_script_message_handler("fenster")
        self.view = v = WebKit2.WebView(web_context=ctx, user_content_manager=ucm)
        Gio.bus_get(Gio.BusType.SESSION, None, self.bus)
        s = v.get_settings()
        s.set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.ALWAYS)
        s.set_enable_developer_extras("--debug" in sys.argv)
        s.set_media_playback_requires_user_gesture(False)
        s.set_enable_back_forward_navigation_gestures(False)
        v.set_background_color(Gdk.RGBA(0.043, 0.059, 0.094, 1))
        v.connect("button-press-event", self.side)
        v.connect("decide-policy", self.policy)
        v.connect("create", self.popup)
        v.connect("load-failed", self.again)
        v.connect("load-changed", self.leave)
        v.connect("web-process-terminated", lambda *_: v.load_uri(URL))
        v.connect("context-menu", lambda *_: "--debug" not in sys.argv)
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

    def bus(self, _o, r):
        self.con = Gio.bus_get_finish(r)
        self.con.signal_subscribe("org.raidpool.Shell", "org.raidpool.Shell", "Say", "/org/raidpool/Shell", None, Gio.DBusSignalFlags.NONE, self.said)

    def said(self, _c, _s, _p, _i, _n, args):
        """Nachricht vom Schreibtisch, etwa: Ein Programmfenster wird gezogen."""
        text = args.unpack()[0].replace("\u2028", " ").replace("\u2029", " ")
        self.view.evaluate_javascript(f"window.rpWin?.({text})", -1, None, None, None, None)

    def order(self, _m, r):
        """Auftrag der Startseite, etwa: Dieses Programmfenster gehört in die linke Hälfte."""
        try:
            d = json.loads(r.get_js_value().to_string())
        except ValueError:
            return
        if not isinstance(d, dict) or d.pop("token", "") != self.token or not self.con or not (self.view.get_uri() or "").startswith(URL):
            return
        self.con.call("org.raidpool.Shell", "/org/raidpool/Shell", "org.raidpool.Shell", "Do", GLib.Variant("(s)", (json.dumps(d),)), None, Gio.DBusCallFlags.NO_AUTO_START, 2000, None, None)

    con = None

    def side(self, v, e):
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
