#!/bin/bash
# Läuft im frisch installierten System der Test-VM, sobald sich der Benutzer angemeldet hat. Ergebnisse gehen auf die serielle Schnittstelle
exec > /dev/ttyS0 2>&1
say() { echo "@@ $*"; echo; }
ok() { if [ "$1" = 0 ]; then say "ok   $2"; else say "FEHL $2"; fi; }
for _ in $(seq 120); do [ -s /home/max/.local/share/raidpool-os/key ] && pgrep -u max -f view.py >/dev/null && break; sleep 3; done
sleep 25
sudo -u max env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus gsettings set org.gnome.desktop.session idle-delay 0
K=$(cat /home/max/.local/share/raidpool-os/key)
get() { curl -s -m 60 -b "rpos=$K" "http://localhost:8790/x/os/$1"; }
post() { curl -s -m 60 -b "rpos=$K" -H "Origin: http://localhost:8790" -H "Content-Type: application/json" -d "$2" "http://localhost:8790/x/os/$1"; }
opens() { post launch "{\"id\":\"$1\"}"; echo; for _ in $(seq 30); do sleep 2; get windows | grep -qi "$2" && { ok 0 "$3 öffnet sich"; return; }; done; say "Fenster: $(get windows)"; ok 1 "$3 öffnet sich"; }
STUFE=/home/.pruefung   # liegt außerhalb des Systems und übersteht das Zurückgehen
if [ "$(cat $STUFE 2>/dev/null)" = zurueck ]; then
  cat /proc/cmdline; for _ in $(seq 40); do systemctl is-active -q raidpool-stand && break; systemctl is-failed -q raidpool-stand && break; [ "$(systemctl show -p Result --value raidpool-stand)$(systemctl show -p ExecMainExitTimestampMonotonic --value raidpool-stand)" != success0 ] && break; sleep 3; done
  [ ! -e /usr/local/nach-dem-stand ]; ok $? "System ist wieder wie vorher"
  [ -e /home/max/bleibt ]; ok $? "Eigene Dateien sind noch da"
  [ "$(get updates | python3 -c 'import json,sys;print(sum(x["why"]=="Vor dem Zurückgehen" for x in json.load(sys.stdin)["stands"]))')" = 1 ]; ok $? "Der neuere Stand bleibt erhalten"
  [ "$(systemctl show -p Result --value raidpool-stand)" = success ]; ok $? "Aufräumen danach"
  ls -la /boot /boot/stand; grep -c menuentry /boot/grub/custom.cfg; journalctl -b -u raidpool-stand --no-pager | tail -5
  echo offline > $STUFE; say "bild 9-zurueck"; sleep 8; sync; say ende; echo; exit
fi
if [ "$(cat $STUFE 2>/dev/null)" = offline ]; then
  say "Zustand ohne Netz: $(get state)"
  get state | grep -q '"net": null'; ok $? "Laptop ist offline"
  get apps | grep -q vlc.desktop; ok $? "Programme offline da"
  [ "$(get store | python3 -c 'import json,sys;print(json.load(sys.stdin)["n"])')" -gt 500 ]; ok $? "Marktplatz offline durchsuchbar"
  say "bild 6-offline"; sleep 8
  opens raidpool-dateien.desktop raidpool-programm "Dateimanager"; opens vlc.desktop vlc "VLC"; sleep 6; say "bild 7-dateien-offline"; sleep 8
  sudo -u max XDG_RUNTIME_DIR=/run/user/1000 journalctl --user -b --no-pager | grep -iE "raidpool|Traceback|Error" | tail -15
  say ende; echo; exit
fi
say "Zustand: $(get state)"
say "Verzeichnis: $(get store | head -c 300)"
[ "$(get store | python3 -c 'import json,sys;print(json.load(sys.stdin)["n"])')" -gt 500 ]; ok $? "Programmverzeichnis geladen"
findmnt -no SOURCE /; [ "$(findmnt -no FSTYPE /)" = btrfs ]; ok $? "Aufteilung mit Ständen"
sudo -u max xdg-user-dir DOWNLOAD
sudo -u max env XDG_CURRENT_DESKTOP=raidpool:GNOME xdg-mime query default video/x-matroska | grep -q raidpool-player; ok $? "RAIDPool Player ist der Player"; command -v mpv >/dev/null; ok $? "mpv ist da"
say "bild 3-schreibtisch"; sleep 8
opens raidpool-dateien.desktop raidpool-programm "Dateimanager"; opens google-chrome.desktop chrome "Chrome"; sleep 6; say "bild 4-programme"; sleep 8
N=$(pgrep -fc raidpool_linux); sudo -u max env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user restart raidpool-start; sleep 8; [ "$N" -gt 0 ] && [ "$(pgrep -fc raidpool_linux)" -ge "$N" ]; ok $? "Programme überleben den Neustart der Startseite"
# Programm über den Marktplatz laden, mit den Rechten des Benutzers
for _ in $(seq 60); do systemctl is-active -q raidpool-pending || break; sleep 5; done
say "laden: $(post store '{"id":"com.github.tchx84.Flatseal","on":true}')"
for _ in $(seq 120); do flatpak list --app | grep -q Flatseal && break; sleep 5; done
flatpak list --app | grep -q Flatseal; ok $? "Flatpak ohne Passwortfrage installiert"
! dpkg -l | grep -qE "^ii +(brave|libreoffice-(core|writer))"; ok $? "Brave und LibreOffice sind weg"
apt-get update -q 2>&1 | grep -E "^(E|W):"; [ $? != 0 ]; ok $? "Suche nach Updates ohne Fehler"
dpkg -s gnome-shell gdm3 google-chrome-stable >/dev/null 2>&1; ok $? "GNOME und Chrome sind da"
sudo -u max XDG_CURRENT_DESKTOP=raidpool:zorin:ubuntu:GNOME xdg-mime query default x-scheme-handler/https | grep -q google-chrome; ok $? "Chrome ist der Standardbrowser"
say "groesse: $(get screen)"; ls -l /var/lib/raidpool-os/windows | tail -n +2
say "pending: $(cat /etc/raidpool-os/pending.json 2>/dev/null)"; dpkg -l | awk '/chrome|avatar|raidpool/{print "@@ paket", $2, $3}'
for _ in $(seq 60); do dpkg -s whatsapp-linux >/dev/null 2>&1 && break; sleep 5; done
if dpkg -s whatsapp-linux >/dev/null 2>&1; then pkill -u max chrome; opens whatsapp-linux.desktop whatsapp "WhatsApp"; sleep 40; say "bild 4-whatsapp"; sleep 8; get windows; pkill -u max -x whatsapp; else say "Hinweis: WhatsApp noch nicht geladen (GitHub begrenzt Testrechner)"; fi
get apps | grep -q whatsapp-linux-installer; [ $? != 0 ]; ok $? "WhatsApp-Installer bleibt ausgeblendet"
# Updates
say "suchen: $(post updates '{"do":"check"}')"; for _ in $(seq 60); do [ -s /var/lib/raidpool-os/updates.json ] && ! systemctl is-active -q raidpool-check && break; sleep 4; done
say "gefunden: $(head -c 500 /var/lib/raidpool-os/updates.json)"
say "installieren: $(post updates '{"do":"run"}')"; for _ in $(seq 200); do grep -qE '"(done|bad)"' /run/raidpool-update.json 2>/dev/null && break; sleep 4; done
say "ergebnis: $(cat /run/raidpool-update.json)"; grep -q '"done"' /run/raidpool-update.json; ok $? "Updates installiert"
journalctl -b -u raidpool-update -u raidpool-check -u raidpool-pending --no-pager | tail -12
pkill -u max chrome; sleep 3
# Windows: Download-Link von Microsoft und Start der Maschine mit einem leeren Abbild
sudo -u max python3 - <<'P'
import sys; sys.path.insert(0, "/usr/lib/raidpool-os/lib")
import windows
try:
    print("@@ ok   Microsoft gibt einen Link heraus:", windows.find_link().split("?")[0])
except Exception as e:
    print("@@ Hinweis: kein Link von Microsoft:", repr(e)[:200])
P
D=$(sudo -u max xdg-user-dir DOWNLOAD); sudo -u max mkdir -p "$D"; sudo -u max truncate -s 5G "$D/Win11_Test.iso"; printf CD001 | sudo -u max dd of="$D/Win11_Test.iso" bs=1 seek=32769 conv=notrunc status=none
say "über die Oberfläche: $(post vm '{"do":"install"}')"   # derselbe Weg wie ein Klick
for _ in $(seq 60); do sleep 3; get windows | grep -qi "viewer" && break; done; get windows | grep -qi "viewer"; ok $? "Windows-Fenster öffnet sich"
virsh -c qemu:///system domstate raidpool-windows | grep -q running; ok $? "Windows-Maschine startet"; sleep 12; get windows | grep -qi "viewer"; ok $? "Windows-Fenster bleibt offen"
N=0; for _ in 1 2 3 4 5; do pkill -u max virt-viewer; sleep 2; post vm '{"do":"start"}' >/dev/null; for _ in $(seq 8); do sleep 1; get windows | grep -qi viewer && { N=$((N+1)); break; }; done; done; [ $N = 5 ]; ok $? "Windows-Fenster öffnet sich jedes Mal ($N von 5)"
pgrep -a swtpm | head -1; say "bild 5-windows"; sleep 8
say "über die Oberfläche: $(get vm)"
sudo -u max XDG_RUNTIME_DIR=/run/user/1000 journalctl --user -b --no-pager | grep -iE "raidpool|Traceback|Error" | tail -25
virsh -c qemu:///system destroy raidpool-windows; rm -f "$D/Win11_Test.iso"
# Anmeldung mit Finger und Gesicht: ohne passende Geräte muss alles ruhig bleiben
say "Finger und Gesicht: $(get hello)"; get hello | grep -q '"cams": \[\]'; ok $? "Ohne Infrarot-Kamera kein Gesicht"
python3 -c 'import sys;sys.path.insert(0,"/usr/lib/raidpool-os/lib");import face;face.DIR.mkdir(parents=True,exist_ok=True);face.Eye(True);print("geladen")'; ok $? "Gesichtserkennung lässt sich laden"
grep -q face.py /etc/pam.d/common-auth; ok $? "Gesicht in der Anmeldung eingetragen"; grep -v '^#' /etc/pam.d/common-auth
# Zurück zum vorigen Stand
python3 /usr/lib/raidpool-os/lib/stand.py make Prüfung; ok $? "Stand gemerkt"; cat /boot/grub/custom.cfg; findmnt -t btrfs,swap; swapon --show
touch /usr/local/nach-dem-stand; sudo -u max touch /home/max/bleibt; echo zurueck > $STUFE; I=$(get updates | python3 -c 'import json,sys;print(json.load(sys.stdin)["stands"][0]["id"])')
sync; say neustart; sleep 3; say "zurück zu $I: $(post back "{\"id\":\"$I\"}")"; sleep 120; say "FEHL kein Neustart"; say ende
sleep 2; echo
