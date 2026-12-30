"""Zeigt das Setup im Vollbild. Geladen wird ausschließlich die Seite dieses Geräts, deshalb genügt ein schlichtes Fenster."""
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("WebKit2", "4.1")
from gi.repository import GLib, Gtk, WebKit2  # noqa: E402

BASE = "http://localhost/"
URL = BASE + "#local=" + open("/run/raidpool-setup/local").read().strip()
v = WebKit2.WebView.new_with_context(WebKit2.WebContext.new_ephemeral())

# Zeichnen ohne Grafikbeschleunigung: läuft auf jeder Hardware, und die Seite ist schlicht genug
v.get_settings().set_hardware_acceleration_policy(WebKit2.HardwareAccelerationPolicy.NEVER)


def policy(_v, d, kind):
    if kind == WebKit2.PolicyDecisionType.NAVIGATION_ACTION and not d.get_navigation_action().get_request().get_uri().startswith(BASE):
        d.ignore()
        return True
    return False


v.connect("decide-policy", policy)
v.connect("context-menu", lambda *_: True)
v.connect("load-failed", lambda *_: GLib.timeout_add(800, lambda: v.load_uri(URL) and False) and True)
v.connect("web-process-terminated", lambda *_: v.load_uri(URL))
w = Gtk.Window(title="RAIDPool OS")
w.add(v)
w.fullscreen()
w.show_all()
w.connect("destroy", Gtk.main_quit)
v.load_uri(URL)
Gtk.main()
