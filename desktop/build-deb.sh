#!/bin/sh
# Baut raidpool-os_<Version>_all.deb. Aufruf: build-deb.sh <Ordner der Startseite: raidpool_start/app> <Ausgabe>
set -e
START=$(realpath "$1"); mkdir -p "$2"; OUT=$(realpath "$2"); cd "$(dirname "$0")"
# Version = RAIDPool OS, dahinter die Startseite. Ändert sich eines von beiden, ist es ein Update
V=$(sed -n 's/^VERSION = "\(.*\)"/\1/p' ../setup/raidpool_setup/__init__.py)-$(sed -n 's/^VERSION = "\(.*\)"/\1/p' "$START/server.py")
B=$(mktemp -d); chmod 755 "$B"; L="$B/usr/lib/raidpool-os"
mkdir -p "$B/DEBIAN" "$L/start" "$B/usr/bin" "$B/usr/share/gnome-shell/extensions" "$B/usr/share/gnome-shell/modes" "$B/usr/share/wayland-sessions" \
  "$B/usr/share/gnome-session/sessions" "$B/usr/lib/systemd/user/gnome-session@raidpool.target.d" "$B/usr/lib/systemd/system" "$B/usr/share/pam-configs" \
  "$B/usr/share/icons/hicolor/scalable/apps" "$B/etc/raidpool-os" "$B/usr/share/glib-2.0/schemas" "$B/usr/lib/tmpfiles.d" "$B/usr/share/raidpool-os" "$B/etc/dconf/db/gdm.d" "$B/usr/share/polkit-1/rules.d" "$B/usr/share/applications"
echo "$V" > "$L/version"
install -m 644 data/raidpool.rules "$B/usr/share/polkit-1/rules.d/40-raidpool.rules"
cp -r "$START/." "$L/start/"; cp -r lib web player "$L/"; find "$L" -name __pycache__ -prune -exec rm -rf {} +
chmod 755 "$L"/lib/*.py
# Eigenes Programm (programme/), vorher gebaut. Fehlt es, bleibt der bisherige Player
[ -x ../programme/bau/raidpool-programm ] && install -s -m 755 ../programme/bau/raidpool-programm "$L/raidpool-programm"
ln -s ../lib/raidpool-os/lib/windows.py "$B/usr/bin/raidpool-windows"
ln -s ../lib/raidpool-os/lib/player.py "$B/usr/bin/raidpool-player"
for p in dateien dokument fotos medien markt maschinen einstellungen youtube kalender mail papiere speicher auslastung sicherung; do   # startet das eigene Programm nicht, übernimmt der bisherige Dateimanager
cat > "$B/usr/bin/raidpool-$p" <<X
#!/bin/sh
export QT_QPA_PLATFORM="\${QT_QPA_PLATFORM:-wayland;xcb}"
t=\$(date +%s)
/usr/lib/raidpool-os/raidpool-programm $p "\$@" && exit 0
[ \$((\$(date +%s) - t)) -gt 10 ] && exit 1
case "\$1" in rp:*) shift;; esac
[ $p = dateien ] && exec raidpool "\$@"
[ $p = dokument ] || exit 1
exec google-chrome-stable "\$1"
X
chmod 755 "$B/usr/bin/raidpool-$p"; done
cat > "$B/usr/share/applications/raidpool-dateien.desktop" <<'X'
[Desktop Entry]
Type=Application
Name=Dateien
Comment=Dateien auf diesem Laptop und auf dem Server
Exec=raidpool-dateien %U
Icon=raidpool-web
Categories=System;FileManager;
MimeType=inode/directory;
X-RAIDPool-Icon=folder
X-RAIDPool-Color=#5aa2ff
StartupWMClass=raidpool-dateien
X
eigen() {   # Kennung, Name, Beschreibung, Zeichen, Farbe, Art
cat > "$B/usr/share/applications/raidpool-$1.desktop" <<X
[Desktop Entry]
Type=Application
Name=$2
Comment=$3
Exec=raidpool-$1 %u
Icon=raidpool-web
Categories=$6;
X-RAIDPool-Icon=$4
X-RAIDPool-Color=$5
StartupWMClass=raidpool-$1
X
}
eigen fotos Fotos "Alle Fotos vom Laptop und vom Server" image-multiple "#ff7d86" "Graphics;Photography"
eigen medien Medien "Filme, Serien und Musik" play-box-multiple "#ffb13d" "AudioVideo;Video"
eigen markt Marktplatz "Programme laden und aktuell halten" storefront-outline "#a98bff" "System;PackageManager"
eigen maschinen Maschinen "Windows und andere Systeme in Fenstern" monitor "#ff7eb0" "System;Emulator"
eigen youtube YouTube "Videos, Abos und Playlists" youtube "#ff6a5f" "AudioVideo;Video"
eigen kalender Kalender "Termine aus allen Kalendern und von diesem Laptop" calendar-month "#5aa2ff" "Office;Calendar"
eigen mail Mail "Mails lesen und schreiben, auch ohne Verbindung" email "#ff6a5f" "Network;Email"
echo "MimeType=x-scheme-handler/mailto;" >> "$B/usr/share/applications/raidpool-mail.desktop"
eigen papiere Dokumente "Gescanntes aus Paperless und deine letzten Dateien" file-document "#5aa2ff" "Office"
eigen speicher Speicher "Platz auf diesem Laptop und auf dem Server" harddisk "#2fcfc0" "System"
eigen auslastung Auslastung "Was Laptop und Server gerade leisten" chart-donut "#5fd08a" "System;Monitor"
eigen sicherung Sicherung "Sicherungen und frühere Stände" shield-check "#5fd08a" "System"
eigen einstellungen Einstellungen "Aussehen, Anmelden, Bildschirme und Konto" cog "#9aa8c4" "Settings;System"
M="application/pdf;application/vnd.openxmlformats-officedocument.wordprocessingml.document;application/msword;application/vnd.oasis.opendocument.text;application/rtf;application/vnd.openxmlformats-officedocument.spreadsheetml.sheet;application/vnd.ms-excel;application/vnd.oasis.opendocument.spreadsheet;application/vnd.openxmlformats-officedocument.presentationml.presentation;application/vnd.ms-powerpoint;image/jpeg;image/png;image/webp;image/gif;image/bmp;image/heif;text/plain;text/markdown;"
cat > "$B/usr/share/applications/raidpool-dokumente.desktop" <<X
[Desktop Entry]
Type=Application
Name=Dokumente ansehen
Comment=PDF, Word, Excel, PowerPoint, Bilder und Texte
Exec=raidpool-dokument %f
Icon=raidpool-web
Categories=Office;Viewer;
MimeType=$M
NoDisplay=true
X-RAIDPool-Icon=file-document
X-RAIDPool-Color=#5aa2ff
StartupWMClass=raidpool-dokumente
X
install -D -m 644 data/hintergrund.jpg "$B/usr/share/raidpool-os/hintergrund.jpg"
cat > "$B/usr/share/applications/raidpool-player.desktop" <<'X'
[Desktop Entry]
Type=Application
Name=RAIDPool Player
Comment=Videos in jedem Format
Exec=raidpool-player %U
Icon=raidpool-web
Categories=AudioVideo;Video;Player;
MimeType=video/mp4;video/x-matroska;video/x-msvideo;video/quicktime;video/webm;video/mpeg;video/mp2t;video/x-ms-wmv;
X-RAIDPool-Icon=play-circle
X-RAIDPool-Color=#5aa2ff
StartupWMClass=raidpool-player
X
# Der Avatar startet still mit und zeigt sich im Statusfeld. Nur, wenn er installiert ist; abschalten geht in seinen Einstellungen
mkdir -p "$B/etc/xdg/autostart"
cat > "$B/etc/xdg/autostart/avatar-desktop.desktop" <<'X'
[Desktop Entry]
Type=Application
Name=Avatar
TryExec=/opt/Avatar/avatar-desktop
Exec=/opt/Avatar/avatar-desktop --ozone-platform=x11 --hidden
Icon=avatar-desktop
OnlyShowIn=raidpool;
X
cp -r extension "$B/usr/share/gnome-shell/extensions/raidpool-shell@raidpool"
install -m 644 data/pam-raidpool "$B/usr/share/pam-configs/raidpool"
install -m 644 data/pam-face "$B/usr/share/pam-configs/raidpool-face"
# Schlüsselbund nach Gesicht oder Finger. Ohne den übersetzten Baustein auch kein Eintrag bei der Anmeldung
if [ -f ../programme/bau/pam_raidpool.so ]; then
  install -D -s -m 644 ../programme/bau/pam_raidpool.so "$B/usr/lib/x86_64-linux-gnu/security/pam_raidpool.so"
  install -m 644 data/pam-schluessel "$B/usr/share/pam-configs/raidpool-schluessel"
fi
install -D -m 755 data/initramfs-stand "$B/usr/share/initramfs-tools/scripts/local-premount/raidpool-stand"
install -D -m 755 data/initramfs-hook "$B/usr/share/initramfs-tools/hooks/raidpool-stand"
install -m 644 "$START/web/icon.svg" "$B/usr/share/icons/hicolor/scalable/apps/raidpool-os.svg"
install -m 644 "$START/web/icon.svg" "$B/usr/share/icons/hicolor/scalable/apps/raidpool-web.svg"
install -m 644 data/logo.svg "$B/usr/share/raidpool-os/logo.svg"
P=file:///var/lib/raidpool-os/bild/hintergrund.jpg
cat > "$B/etc/dconf/db/gdm.d/95-raidpool" <<X
[org/gnome/login-screen]
logo='/usr/share/raidpool-os/logo.svg'
[com/ubuntu/login-screen]
background-picture-uri='$P'
background-size='cover'
background-repeat='no-repeat'
background-color='#0b0f18'
[org/gnome/desktop/background]
picture-uri='$P'
picture-uri-dark='$P'
picture-options='zoom'
primary-color='#0b0f18'
X
cat > "$B/usr/share/gnome-shell/modes/raidpool.json" <<'X'
{"parentMode": "user", "enabledExtensions": ["raidpool-shell@raidpool"], "panel": {"left": [], "center": [], "right": []}}
X
cat > "$B/usr/share/wayland-sessions/raidpool.desktop" <<'X'
[Desktop Entry]
Name=RAIDPool OS
Comment=Arbeitsplatz mit der RAIDPool-Startseite
Exec=env GNOME_SHELL_SESSION_MODE=raidpool GDK_DEBUG=portals GTK_MODULES=raidpool-dialog /usr/bin/gnome-session --session=raidpool
TryExec=/usr/bin/gnome-shell
Type=Application
DesktopNames=raidpool:zorin:ubuntu:GNOME
X
G="org.gnome.SettingsDaemon.A11ySettings;org.gnome.SettingsDaemon.Color;org.gnome.SettingsDaemon.Datetime;org.gnome.SettingsDaemon.Housekeeping;org.gnome.SettingsDaemon.Keyboard;org.gnome.SettingsDaemon.MediaKeys;org.gnome.SettingsDaemon.Power;org.gnome.SettingsDaemon.PrintNotifications;org.gnome.SettingsDaemon.Rfkill;org.gnome.SettingsDaemon.ScreensaverProxy;org.gnome.SettingsDaemon.Sharing;org.gnome.SettingsDaemon.Smartcard;org.gnome.SettingsDaemon.Sound;org.gnome.SettingsDaemon.UsbProtection;org.gnome.SettingsDaemon.Wacom;org.gnome.SettingsDaemon.XSettings"
printf '[GNOME Session]\nName=RAIDPool OS\nRequiredComponents=org.gnome.Shell;%s;\n' "$G" > "$B/usr/share/gnome-session/sessions/raidpool.session"
{ printf '[Unit]\nWants=org.gnome.Shell.target raidpool-start.service raidpool-view.service raidpool-dateien.service\n'; printf 'Wants=%s.target\n' $(echo "$G" | tr ';' ' '); } > "$B/usr/lib/systemd/user/gnome-session@raidpool.target.d/raidpool.session.conf"
cat > "$B/usr/lib/systemd/user/raidpool-start.service" <<'X'
[Unit]
Description=RAIDPool Startseite
PartOf=graphical-session.target
[Service]
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/osserver.py
Restart=always
RestartSec=2
X
cat > "$B/usr/lib/systemd/user/raidpool-dateien.service" <<'X'
[Unit]
Description=RAIDPool Dateidienst
PartOf=graphical-session.target
[Service]
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/dateien.py
Restart=always
RestartSec=2
X
[ -f ../programme/bau/libraidpool-dialog.so ] && install -D -s -m 644 ../programme/bau/libraidpool-dialog.so "$B/usr/lib/x86_64-linux-gnu/gtk-3.0/modules/libraidpool-dialog.so"
# Öffnen- und Speichern-Dialog für alle Programme (portal.py). Nur in der eigenen Sitzung, andere Sitzungen behalten ihren
mkdir -p "$B/usr/share/xdg-desktop-portal/portals" "$B/usr/share/dbus-1/services" 
cat > "$B/usr/share/xdg-desktop-portal/portals/raidpool.portal" <<'X'
[portal]
DBusName=org.freedesktop.impl.portal.desktop.raidpool
Interfaces=org.freedesktop.impl.portal.FileChooser;
UseIn=raidpool
X
cat > "$B/usr/share/xdg-desktop-portal/raidpool-portals.conf" <<'X'
[preferred]
default=gnome;gtk;
org.freedesktop.impl.portal.FileChooser=raidpool;gtk;
org.freedesktop.impl.portal.Secret=gnome-keyring;
X
cat > "$B/usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.raidpool.service" <<'X'
[D-BUS Service]
Name=org.freedesktop.impl.portal.desktop.raidpool
Exec=/bin/false
SystemdService=raidpool-portal.service
X
cat > "$B/usr/lib/systemd/user/raidpool-portal.service" <<'X'
[Unit]
Description=RAIDPool Dateidialog für alle Programme
PartOf=graphical-session.target
[Service]
Type=dbus
BusName=org.freedesktop.impl.portal.desktop.raidpool
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/portal.py
X
cat > "$B/usr/lib/systemd/user/raidpool-view.service" <<'X'
[Unit]
Description=RAIDPool Schreibtisch
PartOf=graphical-session.target
After=graphical-session.target raidpool-start.service
[Service]
Environment=GDK_BACKEND=wayland
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/view.py
KillMode=process
Restart=always
RestartSec=2
X
cat > "$B/usr/lib/systemd/system/raidpool-pending.service" <<'X'
[Unit]
Description=RAIDPool OS: ausgewählte Programme laden
After=network-online.target
Wants=network-online.target
ConditionPathExists=/etc/raidpool-os/pending.json
[Service]
Type=oneshot
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/pending.py
TimeoutStartSec=7200
Restart=on-failure
RestartSec=120
[Install]
WantedBy=multi-user.target
X
cat > "$B/usr/lib/systemd/system/raidpool-windows.service" <<'X'
[Unit]
Description=RAIDPool OS: Windows 11 im Hintergrund laden und installieren
After=network-online.target libvirtd.service
Wants=network-online.target
ConditionPathExists=/var/lib/raidpool-os/windows/auto
[Service]
Type=oneshot
UMask=0002
ExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/windows.py auto
TimeoutStartSec=6h
Restart=on-failure
RestartSec=300
[Install]
WantedBy=multi-user.target
X
for u in update:run check:check; do
HOLD=; [ "$u" = update:run ] && HOLD="/usr/bin/systemd-inhibit --what=sleep:shutdown:handle-lid-switch --who=RAIDPool --why=Updates "
cat > "$B/usr/lib/systemd/system/raidpool-${u%:*}.service" <<X
[Unit]
Description=RAIDPool OS: Updates (${u#*:})
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=$HOLD/usr/bin/python3 /usr/lib/raidpool-os/lib/update.py ${u#*:}
TimeoutStartSec=3h
KillMode=mixed
X
done
cat > "$B/usr/lib/systemd/system/raidpool-paket@.service" <<'X'
[Unit]
Description=RAIDPool OS: Programm als Paket oder Snap (%i)
Wants=network-online.target
[Service]
Type=oneshot
ExecStart=/usr/bin/systemd-inhibit --what=sleep:shutdown:handle-lid-switch --who=RAIDPool --why=Programme /usr/bin/python3 /usr/lib/raidpool-os/lib/paket.py %i
TimeoutStartSec=1h
KillMode=mixed
X
cat > "$B/usr/lib/systemd/system/raidpool-check.timer" <<'X'
[Unit]
Description=RAIDPool OS: regelmäßig nach Updates suchen
[Timer]
OnBootSec=4min
OnUnitActiveSec=6h
RandomizedDelaySec=10min
[Install]
WantedBy=timers.target
X
one() { printf '[Unit]\nDescription=RAIDPool OS: %s\n%b[Service]\nType=oneshot\nExecStart=/usr/bin/python3 /usr/lib/raidpool-os/lib/%s\n%b' "$2" "$4" "$3" "$5" > "$B/usr/lib/systemd/system/$1.service"; }
one raidpool-back@ "Zurück zum vorigen Stand" "stand.py back %i"
one raidpool-stand "nach dem Zurückgehen aufräumen" "stand.py done" 'ConditionKernelCommandLine=raidpool.stand\nAfter=local-fs.target\n' '[Install]\nWantedBy=multi-user.target\n'
one raidpool-add@ "Programm aus dem Marktplatz laden" "pending.py add %i" "After=network-online.target\n" "TimeoutStartSec=1h\n"
one raidpool-face@ "Gesicht anlernen" "face.py learn %i"
one raidpool-faceoff@ "Gesicht löschen" "face.py forget %i"
cat > "$B/usr/share/applications/raidpool-mimeapps.list" <<'X'
[Default Applications]
x-scheme-handler/http=google-chrome.desktop
x-scheme-handler/https=google-chrome.desktop
text/html=google-chrome.desktop
inode/directory=raidpool-dateien.desktop;raidpool-files.desktop
video/mp4=raidpool-player.desktop;vlc.desktop
video/x-matroska=raidpool-player.desktop;vlc.desktop
video/x-msvideo=raidpool-player.desktop;vlc.desktop
video/quicktime=raidpool-player.desktop;vlc.desktop
video/webm=raidpool-player.desktop;vlc.desktop
video/mpeg=raidpool-player.desktop;vlc.desktop
video/mp2t=raidpool-player.desktop;vlc.desktop
video/x-ms-wmv=raidpool-player.desktop;vlc.desktop
audio/mpeg=vlc.desktop
audio/flac=vlc.desktop
audio/x-wav=vlc.desktop
audio/mp4=vlc.desktop
audio/ogg=vlc.desktop
X
echo "$M" | tr ';' '\n' | sed -n 's/..*/&=raidpool-dokumente.desktop/p' >> "$B/usr/share/applications/raidpool-mimeapps.list"
echo 'd /var/lib/raidpool-os/windows 2775 root libvirt -' > "$B/usr/lib/tmpfiles.d/raidpool-windows.conf"
printf 'd /var/lib/raidpool-os/bild 0775 root sudo -\nC /var/lib/raidpool-os/bild/hintergrund.jpg 0644 root sudo - /usr/share/raidpool-os/hintergrund.jpg\n' > "$B/usr/lib/tmpfiles.d/raidpool-bild.conf"
cat > "$B/usr/share/glib-2.0/schemas/95_raidpool.gschema.override" <<'X'
[org.gnome.desktop.interface:raidpool]
color-scheme='prefer-dark'
enable-hot-corners=false
[org.gnome.desktop.input-sources:raidpool]
sources=[('xkb', 'de')]
[org.gnome.desktop.background:raidpool]
picture-uri='file:///usr/share/raidpool-os/hintergrund.jpg'
picture-uri-dark='file:///usr/share/raidpool-os/hintergrund.jpg'
picture-options='zoom'
primary-color='#0b0f18'
[org.gnome.mutter:raidpool]
attach-modal-dialogs=false
edge-tiling=false
experimental-features=['scale-monitor-framebuffer', 'x11-randr-fractional-scaling']
[org.gnome.shell.keybindings:raidpool]
show-screenshot-ui=['Print', '<Shift><Super>s']
show-screen-recording-ui=['<Ctrl><Shift><Alt>R', '<Shift><Super>r']
[org.gnome.shell:raidpool]
welcome-dialog-last-shown-version='9999'
enabled-extensions=['raidpool-shell@raidpool']
[com.ubuntu.update-notifier:raidpool]
no-show-notifications=true
regular-auto-launch-interval=3650
[org.gnome.login-screen]
logo='/usr/share/raidpool-os/logo.svg'
[org.gnome.desktop.wm.preferences:raidpool]
button-layout=':minimize,maximize,close'
X
cat > "$B/DEBIAN/control" <<X
Package: raidpool-os
Version: $V
Section: gnome
Priority: optional
Architecture: all
Depends: python3 (>= 3.12), python3-aiohttp, python3-cryptography, python3-gi, python3-gi-cairo, gir1.2-gtk-3.0, gir1.2-webkit2-4.1, gir1.2-soup-3.0, gnome-shell (>= 46), gnome-shell (<< 47), gnome-session-bin, gnome-control-center, network-manager, wireplumber, libpam-runtime, polkitd, flatpak, vlc, xdg-user-dirs, xdg-utils, ffmpeg, 7zip, python3-pil, xdg-desktop-portal, xdg-desktop-portal-gtk
Recommends: raidpool-linux, mpv, fonts-roboto, xorriso, python3-opencv, gstreamer1.0-pipewire, fprintd, libpam-fprintd, btrfs-progs, gstreamer1.0-libav, gstreamer1.0-plugins-bad, gstreamer1.0-plugins-good, gir1.2-gstreamer-1.0, va-driver-all, vainfo, libmpv2, libqt6quick6, libqt6svg6, libqt6dbus6t64, qt6-wayland, qml6-module-qtquick, qml6-module-qtquick-window, qml6-module-qtqml, qml6-module-qtqml-workerscript, qml6-module-qtqml-models, libqt6network6t64, libqt6pdf6, qml6-module-qtquick-pdf, qml6-module-qtquick-controls, qml6-module-qtquick-templates, qml6-module-qtquick-shapes
Maintainer: RAIDPool <noreply@github.com>
Description: RAIDPool OS – Startseite als Schreibtisch
 Sitzung für GNOME, in der die RAIDPool-Startseite der Schreibtisch ist.
 Mit Programmen, Fenstern, Anmeldung über Home Assistant und Windows 11.
X
cat > "$B/DEBIAN/postinst" <<'X'
#!/bin/sh
set -e
pam-auth-update --package
glib-compile-schemas /usr/share/glib-2.0/schemas || true
T=$(sed -n 's/^XKBLAYOUT="\{0,1\}\([a-z]*\).*/\1/p' /etc/default/keyboard 2>/dev/null)
printf "[org/gnome/desktop/input-sources]\nsources=[('xkb', '%s')]\n" "${T:-de}" > /etc/dconf/db/gdm.d/96-raidpool-tastatur || true
command -v dconf >/dev/null && dconf update || true
systemd-tmpfiles --create raidpool-bild.conf || true
# Reste von Brave: Eine Paketquelle ohne Schlüssel lässt jede Suche nach Updates scheitern
dpkg-query -W -f '${Status}' brave-browser 2>/dev/null | grep -q "ok installed" || grep -lis brave /etc/apt/sources.list.d/* 2>/dev/null | xargs -r rm -f
# Updates zeigt der Marktplatz. Die Update-Verwaltung der Grundlage meldet sich nicht mehr von selbst
N=/etc/xdg/autostart/update-notifier.desktop
dpkg-divert --package raidpool-os --rename --divert "$N.aus" --add "$N" >/dev/null 2>&1 || true
pkill -x update-notifier 2>/dev/null || pkill -f /usr/bin/update-notifier 2>/dev/null || true
gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor || true
systemctl enable raidpool-windows.service raidpool-pending.service raidpool-stand.service raidpool-check.timer >/dev/null 2>&1 || true
if [ "$1" = configure ] && [ -n "$2" ] && dpkg --compare-versions "$2" lt 0.4.0; then
  python3 /usr/lib/raidpool-os/lib/pending.py migrate || true
  systemctl start --no-block raidpool-pending.service >/dev/null 2>&1 || true
fi
exit 0
X
cat > "$B/DEBIAN/prerm" <<'X'
#!/bin/sh
set -e
if [ "$1" = remove ]; then dpkg-divert --package raidpool-os --rename --remove /etc/xdg/autostart/update-notifier.desktop >/dev/null 2>&1 || true; fi
[ "$1" = remove ] && pam-auth-update --package --remove raidpool raidpool-face raidpool-schluessel
exit 0
X
chmod 755 "$B/DEBIAN/postinst" "$B/DEBIAN/prerm"
dpkg-deb --root-owner-group --build "$B" "$OUT/raidpool-os_${V}_all.deb"; rm -rf "$B"
