#!/usr/bin/env python3
"""Das Videobild für das Programm YouTube: ein Fenster ohne Rahmen, in dem nur der offizielle Player läuft. Die Erweiterung raidpool-shell legt es
genau hinter die Öffnung im Programm. Aufträge kommen als JSON-Zeilen auf der Eingabe, Meldungen gehen auf die Ausgabe. Aufruf: bildfenster.py <Prozess>"""
import json
import os
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__" and "webkit" not in sys.argv:   # am liebsten über Chrome, dort läuft YouTube am zuverlässigsten
    import bildchrome
    if bildchrome.lauf(sys.argv[1]):
        sys.exit()
import view  # noqa: E402  (stellt auch die Videoausgabe ein)
from gi.repository import Gdk, Gio, GLib, Gtk, Soup, WebKit2  # noqa: E402

SEITE = os.environ.get("RPOS_URL", "http://localhost:8790/") + "yt"
ORT = view.HOME / "youtube"


def raus(d):
    try:
        sys.stdout.write(json.dumps(d) + "\n")
        sys.stdout.flush()
    except (BrokenPipeError, ValueError):
        Gtk.main_quit()


class Bild:
    def __init__(self, eltern):
        ORT.mkdir(parents=True, exist_ok=True, mode=0o700)
        data = WebKit2.WebsiteDataManager(base_data_directory=str(ORT / "web"), base_cache_directory=str(Path(GLib.get_user_cache_dir()) / "raidpool-os/youtube"))
        self.ctx = WebKit2.WebContext.new_with_website_data_manager(data)
        self.jar = self.ctx.get_cookie_manager()
        self.jar.set_persistent_storage(str(ORT / "cookies.sqlite"), WebKit2.CookiePersistentStorage.SQLITE)
        self.jar.set_accept_policy(WebKit2.CookieAcceptPolicy.ALWAYS)   # der Player steckt in einer Seite dieses Laptops, sein Konto gilt dort sonst nicht
        ucm = WebKit2.UserContentManager()
        if view.CODECS:
            ucm.add_script(WebKit2.UserScript.new(view.CODECS, WebKit2.UserContentInjectedFrames.ALL_FRAMES, WebKit2.UserScriptInjectionTime.START, view.TUBE, None))
        ucm.add_script(WebKit2.UserScript.new(view.RUHIG, WebKit2.UserContentInjectedFrames.ALL_FRAMES, WebKit2.UserScriptInjectionTime.END, view.TUBE, None))
        ucm.connect("script-message-received::bild", self.meldung)
        ucm.register_script_message_handler("bild")
        self.v = v = WebKit2.WebView(web_context=self.ctx, user_content_manager=ucm, website_policies=WebKit2.WebsitePolicies(autoplay=WebKit2.AutoplayPolicy.ALLOW))
        s = v.get_settings()
        s.set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.ALWAYS)
        s.set_media_playback_requires_user_gesture(False)
        v.set_background_color(Gdk.RGBA(0, 0, 0, 0))
        v.connect("decide-policy", self.darf)
        v.connect("create", lambda _v, a: raus({"auf": a.get_request().get_uri()}) and None)
        v.connect("context-menu", lambda *_: True)
        v.connect("web-process-terminated", lambda *_: (raus({"weg": 1}), v.load_uri(SEITE)))
        v.connect("load-changed", lambda _v, e: e == WebKit2.LoadEvent.COMMITTED and not (v.get_uri() or "").startswith(SEITE) and v.load_uri(SEITE))
        v.connect("load-failed", lambda *_: GLib.timeout_add(900, lambda: v.load_uri(SEITE) and False) and True)
        w = self.w = Gtk.Window(title=f"bild:{eltern}", decorated=False)
        if vis := w.get_screen().get_rgba_visual():
            w.set_visual(vis)
        w.set_app_paintable(True)
        css = Gtk.CssProvider()
        css.load_from_data(b"window,decoration{background:transparent;box-shadow:none;border:none;margin:0}")
        w.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        w.set_default_size(640, 360)
        w.set_accept_focus(False)
        w.add(v)
        w.connect("destroy", Gtk.main_quit)
        w.connect("realize", lambda *_: self.klick(False))
        self.vor, self.da, self.anm = [], False, None
        c = Soup.Cookie.new("rpos", (view.HOME / "key").read_text().strip(), "localhost", "/", 90 * 86400)
        c.set_http_only(True)
        c.set_same_site_policy(Soup.SameSitePolicy.STRICT)
        self.jar.add_cookie(c, None, lambda *_: v.load_uri(SEITE))
        w.show_all()
        ein = Gio.DataInputStream.new(Gio.UnixInputStream.new(0, False))

        def lies(q, r):
            try:
                z, _ = q.read_line_finish_utf8(r)
            except GLib.Error:
                z = None
            if z is None:   # das Programm ist zu
                return Gtk.main_quit()
            try:
                self.auftrag(json.loads(z))
            except Exception as e:  # noqa: BLE001  (ein schlechter Auftrag darf die übrigen nicht aufhalten)
                print("Auftrag:", e, file=sys.stderr, flush=True)
            q.read_line_async(0, None, lies)
        ein.read_line_async(0, None, lies)

    def klick(self, an):
        """Sonst geht jeder Klick an das Programm davor. Nur bei Werbung und Rückfragen darf er zum Player."""
        import cairo
        if g := self.w.get_window():
            g.input_shape_combine_region(cairo.Region(cairo.RectangleInt(0, 0, 32000, 32000)) if an else cairo.Region(), 0, 0)
            self.w.queue_draw()   # erst mit dem nächsten Bild gilt es

    def js(self, d):
        t = json.dumps(d).replace("\u2028", " ").replace("\u2029", " ")
        self.v.evaluate_javascript(f"window.rein?.({t})", -1, None, None, None, None)

    def auftrag(self, d):
        if "klick" in d:
            self.klick(bool(d["klick"]))
        if "konto" in d:
            return {"stand": self.stand, "anmelden": self.anmelden, "abmelden": self.abmelden, "verlauf": lambda: raus({"auf": "https://www.youtube.com/feed/history"})}[d["konto"]]()
        if not self.da:
            return self.vor.append(d)
        return self.js(d)

    def meldung(self, _m, r):
        if not (self.v.get_uri() or "").startswith(SEITE):
            return
        try:
            d = json.loads(r.get_js_value().to_string())
        except ValueError:
            return
        if d.get("da"):
            self.da = True
            for x in self.vor:
                self.js(x)
            self.vor = []
            self.stand()
        raus(d)

    def darf(self, _v, e, art):
        if art == WebKit2.PolicyDecisionType.RESPONSE:
            return False
        a = e.get_navigation_action()
        if a.get_navigation_type() != WebKit2.NavigationType.LINK_CLICKED:   # was der Player selbst lädt, geht uns nichts an
            return False
        e.ignore()   # Links aus dem Player öffnet das Programm
        raus({"auf": a.get_request().get_uri()})
        return True

    # ---------- Konto: Passwort und Cookies sieht nur dieses Fenster
    def konto(self, f):
        def da(jar, r):
            try:
                n = {c.get_name() for c in jar.get_cookies_finish(r)}
            except GLib.Error:
                n = set()
            f("LOGIN_INFO" in n and bool(n & {"SAPISID", "__Secure-3PAPISID"}))
        self.jar.get_cookies("https://www.youtube.com", None, da)

    def stand(self):
        self.konto(lambda an: raus({"konto": bool(an)}))

    def abmelden(self):
        for u in ("https://www.youtube.com", "https://accounts.google.com", "https://www.google.com", "https://www.google.de"):
            self.jar.get_cookies(u, None, lambda j, r: [j.delete_cookie(c, None, None) for c in j.get_cookies_finish(r)])
        GLib.timeout_add(900, lambda: self.stand() and False)

    def anmelden(self):
        """Anmeldung bei Google in einem schlichten Fenster mit sichtbarer Adresse. Es läuft nichts Eigenes darin mit."""
        if self.anm:
            return self.anm.present()
        v = WebKit2.WebView(web_context=self.ctx)
        self.anm = w = Gtk.Window(title="Bei YouTube anmelden")
        k = Gtk.HeaderBar(title="Bei YouTube anmelden", show_close_button=True)
        w.set_titlebar(k)
        w.set_default_size(560, 760)
        b = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        hin = Gtk.Label(label="", wrap=True, margin=16, no_show_all=True)
        b.pack_start(hin, False, False, 0)
        b.pack_start(v, True, True, 0)
        w.add(b)

        def fertig(an):
            if an and self.anm is w:
                raus({"konto": True, "neu": 1})
                w.destroy()

        def lief(_v, e):
            u = v.get_uri() or ""
            k.set_subtitle("/".join(u.split("/")[:3]))
            if "/signin/rejected" in u:
                hin.set_text("Google lässt die Anmeldung in diesem Fenster gerade nicht zu. Es liegt nicht an deinem Passwort. Videos laufen trotzdem, nur ohne dein Premium.")
                hin.show()
            if e == WebKit2.LoadEvent.FINISHED and u.startswith("https://www.youtube.com/"):
                self.konto(fertig)

        def weg(*_):
            self.anm = None
        v.connect("load-changed", lief)
        w.connect("destroy", weg)
        v.load_uri(view.ANMELDEN)
        w.show_all()
        w.present()
        return None


if __name__ == "__main__":
    GLib.set_prgname("raidpool-bild")
    Bild(sys.argv[1])
    Gtk.main()
