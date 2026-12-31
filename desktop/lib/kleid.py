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


def css(acc, dark, round_):
    bg, ink = ("#0d1118", "#f4f6fa") if dark else ("#eef1f6", "#171a22")
    head, win = mix(bg, acc, .07 if dark else .12), mix(bg, acc, .04)
    view, card, line = mix(win, ink, .03) if dark else "#ffffff", mix(win, ink, .07 if dark else .02), mix(win, ink, .14)
    on = "#0a1018"
    c = {"accent_color": acc if dark else mix(acc, "#000000", .3), "accent_bg_color": acc, "accent_fg_color": on, "window_bg_color": win, "window_fg_color": ink, "view_bg_color": view, "view_fg_color": ink, "headerbar_bg_color": head, "headerbar_fg_color": ink,
         "headerbar_backdrop_color": win, "sidebar_bg_color": head, "sidebar_fg_color": ink, "secondary_sidebar_bg_color": head, "card_bg_color": card, "card_fg_color": ink, "dialog_bg_color": card, "dialog_fg_color": ink, "popover_bg_color": card, "popover_fg_color": ink,
         "theme_bg_color": win, "theme_fg_color": ink, "theme_base_color": view, "theme_text_color": ink, "theme_selected_bg_color": acc, "theme_selected_fg_color": on, "insensitive_bg_color": win, "borders": line,
         "theme_unfocused_bg_color": win, "theme_unfocused_fg_color": ink, "theme_unfocused_base_color": view, "unfocused_borders": line}
    r = 999 if round_ else 10
    return "".join(f"@define-color {k} {v};\n" for k, v in c.items()) + f"""
window.background, window.background.csd, .background, dialog.background {{ background-color: {win}; color: {ink}; }}
window.background headerbar.titlebar, window.background.csd headerbar.header-bar.titlebar, headerbar.titlebar, headerbar, .titlebar {{ background: {head}; background-image: none; color: {ink}; border-color: {line}; box-shadow: none; }}
window.background.csd headerbar.header-bar.titlebar:backdrop, headerbar:backdrop, .titlebar:backdrop {{ background: {win}; background-image: none; }}
textview text, treeview.view, .view, list, iconview {{ background-color: {view}; color: {ink}; }}
entry {{ background: {card}; color: {ink}; border-color: {line}; box-shadow: none; }}
entry:focus {{ border-color: {acc}; box-shadow: inset 0 0 0 1px {acc}; }}
*:selected, selection, *::selection {{ background-color: {acc}; color: {on}; }}
menu, .menu, .context-menu, popover.background, popover.background > contents, tooltip.background {{ background-color: {card}; color: {ink}; border-color: {line}; }}
button:not(.titlebutton):not(.flat) {{ border-radius: {r}px; }}
button.suggested-action, button:checked, switch:checked {{ background: {acc}; color: {on}; }}
entry {{ border-radius: {r}px; }}
menu, .context-menu, popover.background > contents {{ border-radius: {18 if round_ else 10}px; }}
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


def wear(d):
    acc, dark = str(d["acc"]).lower(), bool(d["dark"])
    if not re.fullmatch(r"#[0-9a-f]{6}", acc):
        raise ValueError("Unbekannte Farbe")
    text = css(acc, dark, bool(d.get("round", True)))
    under, now, note = base(dark)
    new = "RAIDPool-B" if now == "RAIDPool-A" else "RAIDPool-A"   # laufende Programme lesen neu ein, sobald sich der Name ändert
    here = DATA / "themes" / new
    for v, plain in (("gtk-3.0", f"resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained{'-dark' if dark else ''}.css"), ("gtk-4.0", f"resource:///org/gtk/libgtk/theme/Default/Default-{'dark' if dark else 'light'}.css")):
        (here / v).mkdir(parents=True, exist_ok=True)
        f = THEMES / under / v / "gtk.css"
        (here / v / "gtk.css").write_text(f'@import url("{f.as_uri() if under and f.is_file() else plain}");\n' + text)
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
    NOTE.parent.mkdir(parents=True, exist_ok=True)
    NOTE.write_text(json.dumps({**note, "last": d}))
    chrome()
