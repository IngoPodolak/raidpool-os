#!/bin/bash
# Aufruf: tests/fenster_check.sh <raidpool>   (Ordner mit dem Zweig startseite)
R=$(realpath "$1"); O=$(realpath "$(dirname "$0")/.."); T=$(mktemp -d); mkdir -p "$T/.config/dconf" "$T/.local/share/gnome-shell/extensions" "$T/.local/share/raidpool-os"; mkdir -m 700 "$T/run"
export HOME=$T XDG_CONFIG_HOME=$T/.config XDG_DATA_HOME=$T/.local/share XDG_RUNTIME_DIR=$T/run GSETTINGS_BACKEND=dconf GNOME_SHELL_SESSION_MODE=raidpool R O T
mkdir -p $XDG_DATA_HOME/applications; [ -n "$PROG" ] && printf "[Desktop Entry]\nType=Application\nName=Dateien\nExec=$PROG dateien %%U\nIcon=folder\nStartupWMClass=raidpool-dateien\n" > $XDG_DATA_HOME/applications/raidpool-dateien.desktop
mkdir -p "$T/data/gnome-shell/modes"; echo '{"parentMode": "user", '"${OHNE:+\"hasOverview\": false, }"'"enabledExtensions": ["raidpool-shell@raidpool"], "panel": {"left": [], "center": [], "right": []}}' > "$T/data/gnome-shell/modes/raidpool.json"
export XDG_DATA_DIRS=$T/data:/usr/local/share:/usr/share
cp -r "$O/desktop/extension" "$XDG_DATA_HOME/gnome-shell/extensions/raidpool-shell@raidpool"
timeout 330 dbus-run-session bash -c '
eval $(dbus-launch --sh-syntax | sed "s/DBUS_SESSION_BUS/DBUS_SYSTEM_BUS/g"); python3.12 -m dbusmock --system --template logind >/dev/null 2>&1 & sleep 1.5
gsettings set org.gnome.shell welcome-dialog-last-shown-version 9999
[ -n "$GROSS" ] && for k in picture-uri picture-uri-dark; do gsettings set org.gnome.desktop.background $k "file://$GROSS"; done
gnome-shell --headless --unsafe-mode --wayland $([ -n "$X11" ] || echo --no-x11) --virtual-monitor 1920x1200 ${ZWEI:+--virtual-monitor $ZWEI} >$T/shell.log 2>&1 & sleep 7
export WAYLAND_DISPLAY=wayland-0 GDK_BACKEND=wayland WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS=1
(cd $O; RPOS_START=$R/raidpool_start/app RPOS_CLIENT=$R/linux exec python3 tests/desk_demo.py >$T/key 2>/dev/null) & D=$!; sleep 3; grep -v Bitte $T/key | tail -1 | tr -d "\n" > $XDG_DATA_HOME/raidpool-os/key
python3.12 $O/desktop/lib/view.py >/dev/null 2>&1 & sleep 9
python3.12 ${CHECK:-$O/tests/fenster_check.py} 2>&1; E=$?; kill $D; exit $E' 2>/dev/null
E=$?; grep -E "JS ERROR" "$T/shell.log" | sort -u | head; rm -rf "$T"; exit $E
