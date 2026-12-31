#!/bin/bash
# Baut das Abbild für den Setup-Stick in einem Debian-13-Container (als root).
# Aufruf: build.sh <Ordner mit den Paketen raidpool-os und raidpool-linux> <Ausgabe>
set -euo pipefail
DEBS=$(realpath "$1"); mkdir -p "$2"; OUT=$(realpath "$2"); HERE=$(cd "$(dirname "$0")" && pwd)
V=$(sed -n 's/^VERSION = "\(.*\)"/\1/p' "$HERE/../setup/raidpool_setup/__init__.py")
W=$(mktemp -d /var/tmp/stick.XXXX); cd "$W"
lb config --distribution trixie --architectures amd64 --archive-areas "main contrib non-free-firmware" --binary-images iso-hybrid \
  --bootloaders grub-efi,grub-pc --uefi-secure-boot enable --debian-installer none --memtest none --apt-recommends false --firmware-chroot true \
  --iso-volume RAIDPOOLOS --iso-application "RAIDPool OS Setup" --image-name raidpool-os-setup --compression xz \
  --bootappend-live "boot=live components quiet splash loglevel=3 hostname=raidpoolos locales=de_DE.UTF-8 keyboard-layouts=de timezone=Europe/Berlin nopersistence"
cp "$HERE/packages.list.chroot" config/package-lists/raidpool.list.chroot
# Hilfsprogramm von Proxmox, das dem Installer die Antworten beilegt
curl -fsSL -o config/archives/proxmox.key.chroot https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg
gpg --no-default-keyring --keyring ./config/archives/proxmox.key.chroot --export --armor > config/archives/proxmox.tmp && mv config/archives/proxmox.tmp config/archives/proxmox.key.chroot
echo "deb http://download.proxmox.com/debian/pve trixie pve-no-subscription" > config/archives/proxmox.list.chroot
# Startet ohne Tastendruck, auch ohne Bildschirm. Das Menü erscheint nur bei gedrückter Esc- oder Umschalttaste
mkdir -p config/bootloaders
cp -r /usr/share/live/build/bootloaders/grub-pc config/bootloaders/
printf 'set default=0\nset timeout_style=hidden\nset timeout=2\n' >> config/bootloaders/grub-pc/config.cfg
cat config/bootloaders/grub-pc/config.cfg
mkdir -p config/archives config/includes.chroot config/hooks/normal
printf 'Package: *\nPin: origin download.proxmox.com\nPin-Priority: 1\n\nPackage: proxmox-auto-install-assistant\nPin: origin download.proxmox.com\nPin-Priority: 990\n' > config/archives/proxmox.pref.chroot
S=config/includes.chroot/usr/share/raidpool-setup
cp -r "$HERE/files/." config/includes.chroot/
mkdir -p "$S/packages" "$S/server"
cp -r "$HERE/../setup/raidpool_setup" "$HERE/../setup/web" "$HERE/../setup/catalog.json" "$S/"
cp "$HERE/../server/raidpool-server.py" "$S/server/"; cp "$HERE/../desktop/lib/windows.py" "$HERE/../desktop/lib/start.py" "$S/"; cp "$DEBS"/*.deb "$S/packages/"
find "$S" -name __pycache__ -prune -exec rm -rf {} +
install -m 755 "$HERE/hook.sh" config/hooks/normal/9000-raidpool.hook.chroot
lb build
mv ./*.iso "$OUT/raidpool-os-setup-$V.iso"
cd "$OUT"; sha256sum "raidpool-os-setup-$V.iso" > "raidpool-os-setup-$V.iso.sha256"; ls -l "$OUT"; rm -rf "$W"
