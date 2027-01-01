"""Programme tragen dieselben Farben wie der Schreibtisch: hell oder dunkel, Akzentfarbe, runde Formen.
Gilt für Programme mit GTK und für Chrome, das seine Farben von GTK übernimmt. Eigene Anpassungen des Benutzers bleiben unberührt."""
import json
import os
import re
import subprocess
from pathlib import Path

CONF = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
DATA, THEMES = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share"), Path("/usr/share/themes")
CHROME, NOTE = CONF / "google-chrome", CONF / "raidpool-os/kleid.json"
LINE = '@import url("raidpool.css");\n'


def mix(a, b, k):
    x, y = (tuple(int(c[i:i + 2], 16) for i in (1, 3, 5)) for c in (a, b))
    return "#" + "".join(f"{round(p + (q - p) * k):02x}" for p, q in zip(x, y))


def css(acc, dark, round_, glas=False):
    bg, ink = ("#0d1118", "#f4f6fa") if dark else ("#eef1f6", "#171a22")
    head, win = mix(bg, acc, .07 if dark else .12), mix(bg, acc, .04)
    view, card, line = mix(win, ink, .03) if dark else "#ffffff", mix(win, ink, .07 if dark else .02), mix(win, ink, .14)
    on = "#0a1018"
    c = {"accent_color": acc if dark else mix(acc, "#000000", .3), "accent_bg_color": acc, "accent_fg_color": on, "window_bg_color": win, "window_fg_color": ink, "view_bg_color": view, "view_fg_color": ink, "headerbar_bg_color": head, "headerbar_fg_color": ink,
         "headerbar_backdrop_color": win, "sidebar_bg_color": head, "sidebar_fg_color": ink, "secondary_sidebar_bg_color": head, "card_bg_color": card, "card_fg_color": ink, "dialog_bg_color": card, "dialog_fg_color": ink, "popover_bg_color": card, "popover_fg_color": ink,
         "theme_bg_color": win, "theme_fg_color": ink, "theme_base_color": view, "theme_text_color": ink, "theme_selected_bg_color": acc, "theme_selected_fg_color": on, "insensitive_bg_color": win, "borders": line,
         "theme_unfocused_bg_color": win, "theme_unfocused_fg_color": ink, "theme_unfocused_base_color": view, "unfocused_borders": line}
    if glas:   # die neueren GNOME-Programme malen Kopf und Seitenleiste mit diesen Farben noch einmal über das Fenster
        c.update(dict.fromkeys(("headerbar_bg_color", "headerbar_backdrop_color", "sidebar_bg_color", "sidebar_backdrop_color", "secondary_sidebar_bg_color", "secondary_sidebar_backdrop_color"), "transparent"))
    r = 999 if round_ else 10
    return "".join(f"@define-color {k} {v};\n" for k, v in c.items()) + f"""
window.background, window.background.csd, .background, dialog.background {{ background-color: {win}; color: {ink}; }}
window.background headerbar.titlebar, window.background.csd headerbar.header-bar.titlebar, headerbar.titlebar, headerbar, .titlebar {{ background: {head}; background-image: none; color: {ink}; border-color: {line}; box-shadow: none; }}
window.background.csd headerbar.header-bar.titlebar:backdrop, headerbar:backdrop, .titlebar:backdrop {{ background: {win}; background-image: none; }}
textview text, treeview.view, .view, list, iconview {{ background-color: {view}; color: {ink}; }}
entry {{ background: {card}; color: {ink}; border-color: {line}; box-shadow: none; }}
entry:focus {{ border-color: {acc}; box-shadow: inset 0 0 0 1px {acc}; }}
*:selected, selection {{ background-color: {acc}; color: {on}; }}
menu, .menu, .context-menu, popover.background, popover.background > contents, tooltip.background {{ background-color: {card}; color: {ink}; border-color: {line}; }}
button:not(.titlebutton):not(.flat) {{ border-radius: {r}px; }}
button.suggested-action, button:checked, switch:checked {{ background: {acc}; color: {on}; }}
entry {{ border-radius: {r}px; }}
menu, .context-menu, popover.background > contents {{ border-radius: {18 if round_ else 10}px; }}
/* Knöpfe zum Ablegen, Vergrößern und Schließen: dieselben Kreise wie in den eigenen Programmen. Chrome zeichnet seine nach diesen */
headerbar button.titlebutton, .titlebar button.titlebutton, windowcontrols > button {{ min-width: 32px; min-height: 32px; padding: 0; margin: 0 4px; border: none; box-shadow: none; background: none; color: {ink}; }}
headerbar button.titlebutton, .titlebar button.titlebutton {{ border-radius: {r}px; background-color: alpha({ink}, .12); background-image: none; -gtk-icon-shadow: none; }}
headerbar button.titlebutton:hover, .titlebar button.titlebutton:hover {{ background-color: alpha({ink}, .2); }}
windowcontrols > button > image {{ min-width: 32px; min-height: 32px; padding: 0; margin: 0; border-radius: {r}px; background-color: alpha({ink}, .12); box-shadow: none; }}
windowcontrols > button:hover > image {{ background-color: alpha({ink}, .2); }}
window.csd:not(.maximized):not(.fullscreen), window.csd:not(.maximized):not(.fullscreen):not(.popup) > decoration, window.csd:not(.maximized):not(.fullscreen) > decoration:backdrop {{ border-radius: {24 if round_ else 10}px; }}
window.csd > headerbar.titlebar, window.csd > .titlebar {{ border-top-left-radius: {24 if round_ else 10}px; border-top-right-radius: {24 if round_ else 10}px; }}
headerbar.titlebar, .titlebar:not(headerbar), headerbar {{ padding-left: 10px; padding-right: 10px; }}
""" + (glass(dark) if glas else "")


def glass(dark):
    """Fenster durchsichtig wie die eigenen. Den unscharfen Grund dahinter legt die Erweiterung. Menüs und Dialoge bleiben deckend, sonst wären sie schwer zu lesen."""
    c, view = ("rgba(22,24,28,.65)", "rgba(255,255,255,.045)") if dark else ("rgba(255,255,255,.72)", "rgba(255,255,255,.35)")
    return f"""
window.background, window.background.csd {{ background-color: {c}; background-image: none; }}
window.background .background, window.background headerbar, window.background headerbar.titlebar, window.background.csd headerbar.header-bar.titlebar, window.background headerbar:backdrop, window.background.csd headerbar.header-bar.titlebar:backdrop, window.background .titlebar, window.background .titlebar:backdrop,
window.background stack, window.background scrolledwindow, window.background viewport, window.background notebook, window.background notebook > stack, window.background placessidebar, window.background .sidebar, window.background .sidebar-pane, window.background .navigation-sidebar, window.background toolbar, window.background searchbar > revealer > box, window.background actionbar > revealer > box, window.background statusbar {{ background-color: transparent; background-image: none; }}
window.background textview, window.background iconview, window.background treeview.view:not(:selected), window.background list, window.background .view:not(:selected):not(text) {{ background-color: transparent; }}
window.background textview > text {{ background-color: {view}; }}
window.background > headerbar.titlebar, window.background.csd > headerbar.header-bar.titlebar, window.background > headerbar.titlebar:backdrop, window.background.csd > headerbar.header-bar.titlebar:backdrop, window.background > .titlebar, window.background > .titlebar:backdrop {{ background-color: {c}; border-color: transparent; }}
window.background popover.background, window.background dialog.background {{ background-color: transparent; }}
"""


def busy():
    """Läuft Chrome? Dann schriebe es seine Einstellungen beim Beenden wieder darüber."""
    try:
        return Path("/proc", os.readlink(CHROME / "SingletonLock").rsplit("-", 1)[1]).exists()
    except (OSError, IndexError):
        return False


def chrome():
    """Chrome auf die Farben des Systems stellen, einmalig und nur, wenn dort noch kein eigenes Design gewählt ist."""
    done = read()
    if not Path("/usr/share/applications/google-chrome.desktop").exists() or busy():
        return
    new = not (CHROME / "Default/Preferences").exists()
    for f in [CHROME / "Default/Preferences"] if new else sorted(CHROME.glob("*/Preferences")):
        if f.parent.name in done.get("chrome", []) or not re.fullmatch(r"Default|Profile \d+", f.parent.name):
            continue
        try:
            d = json.loads(f.read_text()) if f.exists() else {}
        except (OSError, ValueError):
            continue
        t = d.setdefault("extensions", {}).setdefault("theme", {})
        if not t.get("id") and not d.get("browser", {}).get("theme", {}).get("user_color2"):
            t["system_theme"] = 1
            f.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
            tmp = f.with_suffix(".raidpool")
            tmp.write_text(json.dumps(d))
            tmp.chmod(0o600)
            tmp.replace(f)
        done.setdefault("chrome", []).append(f.parent.name)
    NOTE.parent.mkdir(parents=True, exist_ok=True)
    NOTE.write_text(json.dumps(done))


def base(dark):
    """Das Design der Grundlage, auf dem das eigene aufbaut."""
    now = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "gtk-theme"], capture_output=True, text=True, timeout=10).stdout.strip().strip("'")
    note = read()
    if now and not now.startswith("RAIDPool"):
        note["base"] = now
    name = re.sub(r"-(Dark|Light)$", "", note.get("base") or "ZorinBlue")
    for n in (name + ("-Dark" if dark else "-Light"), name, "ZorinBlue" + ("-Dark" if dark else "-Light")):
        if (THEMES / n / "gtk-3.0/gtk.css").is_file():
            return n, now, note
    return "", now, note


def read():
    try:
        return json.loads(NOTE.read_text())
    except (OSError, ValueError):
        return {}


ZEICHEN = {"window-minimize": "M19,13H5V11H19V13Z", "window-maximize": "M4,4H20V20H4V4M6,8V18H18V8H6Z", "window-restore": "M4,8H8V4H20V16H16V20H4V8M16,8V14H18V6H10V8H16M6,12V18H14V12H6Z",
           "window-close": "M19,6.41L17.59,5L12,10.59L6.41,5L5,6.41L10.59,12L5,17.59L6.41,19L12,13.41L17.59,19L19,17.59L13.41,12L19,6.41Z"}


def icons(s, note):
    """Die vier Fensterzeichen wie in den eigenen Programmen, alles andere kommt weiter aus der bisherigen Sammlung."""
    now = subprocess.run([*s[:1], "get", *s[2:], "icon-theme"], capture_output=True, text=True, timeout=10).stdout.strip().strip("'")
    if now and now != "RAIDPool":
        note["icons"] = now
    here = DATA / "icons/RAIDPool"
    (here / "scalable/actions").mkdir(parents=True, exist_ok=True)
    for n, p in ZEICHEN.items():
        (here / f"scalable/actions/{n}-symbolic.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="2 2 20 20"><path fill="#2e3436" d="{p}"/></svg>')
    (here / "index.theme").write_text(f"[Icon Theme]\nName=RAIDPool\nInherits={note.get('icons') or 'Adwaita'},Adwaita,hicolor\nDirectories=scalable/actions\n\n[scalable/actions]\nContext=Actions\nSize=16\nMinSize=8\nMaxSize=512\nType=Scalable\n")
    if now != "RAIDPool":
        subprocess.run([*s, "icon-theme", "RAIDPool"], timeout=10, check=False)


def wear(d):
    acc, dark = str(d["acc"]).lower(), bool(d["dark"])
    if not re.fullmatch(r"#[0-9a-f]{6}", acc):
        raise ValueError("Unbekannte Farbe")
    text = css(acc, dark, bool(d.get("round", True)), bool(d.get("glas")))
    under, now, note = base(dark)
    new = "RAIDPool-B" if now == "RAIDPool-A" else "RAIDPool-A"   # laufende Programme lesen neu ein, sobald sich der Name ändert
    here = DATA / "themes" / new
    for v, plain in (("gtk-3.0", f"resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained{'-dark' if dark else ''}.css"), ("gtk-4.0", f"resource:///org/gtk/libgtk/theme/Default/Default-{'dark' if dark else 'light'}.css")):
        (here / v).mkdir(parents=True, exist_ok=True)
        f = THEMES / under / v / "gtk.css"
        # Bei GTK 3 beginnt das Fenster erst unter der Titelzeile, rund ist es dort also nur unten
        eck = "window.csd:not(.maximized):not(.fullscreen) { border-top-left-radius: 0; border-top-right-radius: 0; }\n" if v == "gtk-3.0" else ""
        (here / v / "gtk.css").write_text(f'@import url("{f.as_uri() if under and f.is_file() else plain}");\n' + text + eck)
    (here / "index.theme").write_text(f"[Desktop Entry]\nType=X-GNOME-Metatheme\nName={new}\n[X-GNOME-Metatheme]\nGtkTheme={new}\n")
    p = CONF / "gtk-4.0"   # neuere GNOME-Programme beachten nur diese Datei
    p.mkdir(parents=True, exist_ok=True)
    (p / "raidpool.css").write_text(text)
    own = p / "gtk.css"
    old = own.read_text() if own.exists() else ""
    if LINE not in old and not own.is_symlink():   # was der Benutzer selbst eingetragen hat, steht dahinter und gewinnt
        own.write_text(LINE + old)
    s = ["gsettings", "set", "org.gnome.desktop.interface"]
    subprocess.run([*s, "color-scheme", "prefer-dark" if dark else "prefer-light"], timeout=10, check=False)
    subprocess.run([*s, "gtk-theme", new], timeout=10, check=False)
    icons(s, note)
    NOTE.parent.mkdir(parents=True, exist_ok=True)
    NOTE.write_text(json.dumps({**note, "last": d}))
    chrome()
