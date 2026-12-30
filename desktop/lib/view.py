#!/usr/bin/env python3
"""Fenster der Startseite. Größe und Lage bestimmt die Erweiterung raidpool-shell."""
import json
import os
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("WebKit2", "4.1")
gi.require_version("Soup", "3.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Soup, WebKit2  # noqa: E402

URL = os.environ.get("RPOS_URL", "http://localhost:8790/")
HOME = Path(GLib.get_user_data_dir()) / "raidpool-os"


class View(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.raidpool.Start", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        if self.get_windows():
            return
        data = WebKit2.WebsiteDataManager(base_data_directory=str(HOME / "web"), base_cache_directory=str(Path(GLib.get_user_cache_dir()) / "raidpool-os"))
        ctx = WebKit2.WebContext.new_with_website_data_manager(data)
        jar = ctx.get_cookie_manager()
        jar.set_persistent_storage(str(HOME / "web-cookies.sqlite"), WebKit2.CookiePersistentStorage.SQLITE)
        self.view = v = WebKit2.WebView.new_with_context(ctx)
        s = v.get_settings()
        s.set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.ALWAYS)
        s.set_enable_developer_extras("--debug" in sys.argv)
        s.set_media_playback_requires_user_gesture(False)
        s.set_enable_back_forward_navigation_gestures(False)
        v.set_background_color(Gdk.RGBA(0.043, 0.059, 0.094, 1))
        v.connect("decide-policy", self.policy)
        v.connect("create", self.popup)
        v.connect("load-failed", self.again)
        v.connect("load-changed", self.leave)
        v.connect("web-process-terminated", lambda *_: v.load_uri(URL))
        v.connect("context-menu", lambda *_: "--debug" not in sys.argv)
        w = Gtk.ApplicationWindow(application=self, title="RAIDPool", decorated=False)
        w.set_wmclass("raidpool-start", "raidpool-start")
        g = Gdk.Display.get_default().get_monitor(0).get_geometry()
        w.set_default_size(g.width, g.height)
        w.connect("delete-event", lambda *_: True)   # der Schreibtisch lässt sich nicht schließen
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

    def again(self, v, _e, uri, _err):
        if uri.startswith(URL):   # der Dienst braucht nach der Anmeldung einen Moment
            GLib.timeout_add(700, lambda: v.load_uri(URL) and False)
            return True
        return False

    def outside(self, uri):
        if uri.startswith(("http://", "https://", "mailto:")):
            Gio.AppInfo.launch_default_for_uri_async(uri, None, None, None)

    def leave(self, v, event):
        """Der Schreibtisch selbst verlässt die Startseite nie. Suchergebnisse und Webseiten öffnet der Browser."""
        uri = v.get_uri() or ""
        if event != WebKit2.LoadEvent.STARTED or uri.startswith((URL, "about:")):
            return
        try:
            ha = json.loads(Path("/etc/raidpool-os/config.json").read_text()).get("ha", "")
            own = json.loads((HOME / "own.json").read_text()).get("ha", "") if (HOME / "own.json").exists() else ""
        except (OSError, ValueError):
            ha = own = ""
        if any(x and uri.startswith(x + "/auth/") for x in (ha, own)):   # Anmeldung über Home Assistant
            return
        v.stop_loading()
        self.outside(uri)

    def policy(self, v, d, kind):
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
