#!/usr/bin/env python3
"""Die geöffnete Unterhaltung für das Programm Mail: ein Fenster ohne Rahmen hinter der Öffnung im Programm, wie bildfenster.py für YouTube.
Mails mit Gestaltung brauchen einen Browser. In diesem laufen keine fremden Skripte, und er behält nichts. Aufruf: briefbild.py <Prozess>"""
import json
import os
import sys
from pathlib import Path

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.require_version("Soup", "3.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Soup, WebKit2  # noqa: E402

BASIS = os.environ.get("RPOS_URL", "http://localhost:8790/")
KEY = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os/key"
LINKS = ("https://", "http://", "mailto:")


def raus(d):
    try:
        sys.stdout.write(json.dumps(d) + "\n")
        sys.stdout.flush()
    except (BrokenPipeError, ValueError):
        Gtk.main_quit()


class Brief:
    def __init__(self, eltern):
        ctx = WebKit2.WebContext.new_ephemeral()
        ucm = WebKit2.UserContentManager()
        ucm.connect("script-message-received::bild", self.meldung)
        ucm.register_script_message_handler("bild")
        self.v = v = WebKit2.WebView(web_context=ctx, user_content_manager=ucm)
        v.get_settings().set_enable_webgl(False)
        v.set_background_color(Gdk.RGBA(0, 0, 0, 0))
        v.connect("decide-policy", self.darf)
        v.connect("create", lambda _v, a: self.link(a.get_request().get_uri()))
        v.connect("context-menu", lambda *_: True)
        v.connect("web-process-terminated", lambda *_: self.neu())
        v.connect("load-failed", lambda *_: GLib.timeout_add(900, self.neu) and True)
        w = self.w = Gtk.Window(title=f"bild:{eltern}", decorated=False)
        if vis := w.get_screen().get_rgba_visual():
            w.set_visual(vis)
        w.set_app_paintable(True)
        css = Gtk.CssProvider()
        css.load_from_data(b"window,decoration{background:transparent;box-shadow:none;border:none;margin:0}")
        w.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        w.set_default_size(700, 600)
        w.set_accept_focus(False)
        w.add(v)
        w.connect("destroy", Gtk.main_quit)
        self.vor, self.da = [], False
        c = Soup.Cookie.new("rpos", KEY.read_text().strip(), "localhost", "/", 90 * 86400)
        c.set_http_only(True)
        c.set_same_site_policy(Soup.SameSitePolicy.STRICT)
        ctx.get_cookie_manager().add_cookie(c, None, lambda *_: self.neu())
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
                d = json.loads(z)
                self.js(d) if self.da else self.vor.append(d)
            except Exception as e:  # noqa: BLE001
                print("Auftrag:", e, file=sys.stderr, flush=True)
            q.read_line_async(0, None, lies)
        ein.read_line_async(0, None, lies)

    def neu(self):
        self.da = False
        self.v.load_uri(BASIS + "brief")
        return False

    def js(self, d):
        t = json.dumps(d).replace("\u2028", " ").replace("\u2029", " ")
        self.v.evaluate_javascript(f"window.rein?.({t})", -1, None, None, None, None)

    def meldung(self, _m, r):
        if not (self.v.get_uri() or "").startswith(BASIS):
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
        raus(d)

    def link(self, u):
        if u.startswith(LINKS):
            raus({"auf": u})

    def darf(self, _v, e, art):
        if art == WebKit2.PolicyDecisionType.RESPONSE:
            return False
        a = e.get_navigation_action()
        u = a.get_request().get_uri()
        if a.get_navigation_type() != WebKit2.NavigationType.LINK_CLICKED and u.startswith((BASIS, "about:")):
            return False
        e.ignore()   # Links öffnet der Browser, niemals dieses Fenster
        if a.get_navigation_type() == WebKit2.NavigationType.LINK_CLICKED:
            self.link(u)
        return True


if __name__ == "__main__":
    GLib.set_prgname("raidpool-bild")
    Brief(sys.argv[1])
    Gtk.main()
