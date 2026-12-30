"""Server: Proxmox VE ohne Rückfragen installieren. Der Stick lädt den offiziellen Installer, legt die Antworten bei und startet
ihn direkt aus dem Speicher. Nach dem Neustart richtet server/raidpool-server.py Home Assistant ein."""
import base64
import gzip
import hashlib
import json
import os
import re

ISO = "https://enterprise.proxmox.com/iso/"
W = "/run/rp"
SERVER = "/usr/share/raidpool-setup/server/raidpool-server.py"


def newest(sums):
    """Neueste Version 9 aus der Prüfsummenliste. Eine neue Hauptversion wird erst nach Prüfung übernommen."""
    found = [(tuple(map(int, m[2].split(".") + [m[3]])), m[1], f"proxmox-ve_{m[2]}-{m[3]}.iso") for m in re.finditer(r"^([0-9a-f]{64})\s+\*?proxmox-ve_(9\.\d+)-(\d+)\.iso$", sums, re.M)]
    if not found:
        raise ValueError("Kein passender Proxmox-Installer gefunden")
    return max(found)[1:]


def toml(s):
    return json.dumps(s, ensure_ascii=False)   # für einfache Zeichenketten gleich wie in TOML


def answer(p, pw_hash):
    return f"""[global]
keyboard = "de"
country = "de"
timezone = "Europe/Berlin"
fqdn = {toml(p['host'] + '.local')}
mailto = "root@localhost.local"
root-password-hashed = {toml(pw_hash)}
reboot-on-error = false

[network]
source = "from-dhcp"

[disk-setup]
filesystem = "ext4"
disk-list = [{toml(os.path.basename(p['disk']))}]

[first-boot]
source = "from-iso"
ordering = "fully-up"
"""


def first_boot(p, program):
    """Eine Datei für den ersten Start. Die Zugangsdaten darin löscht das Programm, sobald alles eingerichtet ist."""
    cfg = {k: p[k] for k in ("name", "user", "password", "host", "restore", "remote", "domain")}
    cfg["apps"] = [{k: a[k] for k in ("id", "n", "slug", "repo", "todo", "link") if k in a} for a in p["apps"]]
    pack = lambda b: base64.b64encode(gzip.compress(b, mtime=0)).decode()  # noqa: E731
    return f"""#!/bin/bash
# Erster Start des RAIDPool-Servers
set -eu
umask 077
mkdir -p /opt/raidpool-server /etc/raidpool-server
base64 -d <<'X' | gzip -d > /opt/raidpool-server/server.py
{pack(program)}
X
base64 -d <<'X' | gzip -d > /etc/raidpool-server/setup.json
{pack(json.dumps(cfg, ensure_ascii=False).encode())}
X
cat > /etc/systemd/system/raidpool-server.service <<'X'
[Unit]
Description=RAIDPool-Server einrichten
After=network-online.target pve-guests.service
Wants=network-online.target
ConditionPathExists=/etc/raidpool-server/setup.json
[Service]
ExecStartPre=/bin/bash /opt/raidpool-server/prepare.sh
ExecStart=/usr/bin/python3 /opt/raidpool-server/server.py
Restart=on-failure
RestartSec=20
TimeoutStartSec=1800
[Install]
WantedBy=multi-user.target
X
cat > /opt/raidpool-server/prepare.sh <<'X'
set -e
export DEBIAN_FRONTEND=noninteractive
# Ohne Abo nutzt Proxmox die freie Paketquelle
for f in /etc/apt/sources.list.d/pve-enterprise.sources /etc/apt/sources.list.d/ceph.sources; do [ -e "$f" ] && mv "$f" "$f.aus"; done
. /etc/os-release
cat > /etc/apt/sources.list.d/proxmox.sources <<R
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: $VERSION_CODENAME
Components: pve-no-subscription
Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg
R
apt-get update -q
apt-get install -yq avahi-daemon avahi-utils python3-aiohttp xz-utils curl
X
systemctl daemon-reload
systemctl enable --now --no-block raidpool-server.service
# Diese Datei enthält Zugangsdaten
rm -f -- "$0"
"""


async def install(p, run, step, catalog):
    step("load", "Proxmox laden")
    sums = await run("curl", "-fsSL", "--retry", "3", ISO + "SHA256SUMS")
    want, name = newest(sums) if not run.dry else ("0" * 64, "proxmox-ve_9.0-1.iso")
    await run("mkdir", "-p", W)
    await run("mount", "-t", "tmpfs", "-o", "size=90%", "tmpfs", W)

    def line(x):
        if m := re.search(r"^\s*(\d+)\s", x):
            step(share=int(m[1]) / 100)
    await run("curl", "-fL", "-C", "-", "--retry", "5", "-o", f"{W}/{name}", ISO + name, line=line)
    if not run.dry:
        with open(f"{W}/{name}", "rb") as fh:
            if hashlib.file_digest(fh, "sha256").hexdigest() != want:
                raise ValueError("Der geladene Proxmox-Installer ist beschädigt")
    step("prepare", "Antworten beilegen")
    pw_hash = (await run("openssl", "passwd", "-6", "-stdin", data=p["password"] + "\n")).strip() or "$6$probe"
    run.write(W + "/answer.toml", answer(p, pw_hash), 0o600)
    program = open(SERVER if os.path.exists(SERVER) else os.path.join(os.path.dirname(__file__), "../../server/raidpool-server.py"), "rb").read()
    run.write(W + "/first-boot.sh", first_boot(p, program), 0o700)
    await run("proxmox-auto-install-assistant", "validate-answer", W + "/answer.toml")
    await run("proxmox-auto-install-assistant", "prepare-iso", f"{W}/{name}", "--fetch-from", "iso", "--answer-file", W + "/answer.toml",
              "--on-first-boot", W + "/first-boot.sh", "--output", W + "/proxmox.iso", "--tmp", W)
    await run("rm", "-f", f"{W}/{name}")
    # Der Installer sucht die ISO unter /proxmox.iso in seinem Startsystem. Angehängt wird sie als zweites Archiv
    await run("xorriso", "-osirrox", "on", "-indev", W + "/proxmox.iso", "-extract", "/boot/linux26", W + "/linux26", "-extract", "/boot/initrd.img", W + "/initrd.img")
    await run("sh", "-c", f"cd {W} && chmod u+w initrd.img && size=$(stat -c %s initrd.img) && truncate -s $(( (size + 511) / 512 * 512 )) initrd.img && echo proxmox.iso | cpio -o -H newc --quiet >> initrd.img && rm proxmox.iso")
    step("handover", "Installer starten")
    await run("kexec", "-l", W + "/linux26", "--initrd=" + W + "/initrd.img", "--command-line=ro ramdisk_size=16777216 rw quiet splash=silent proxmox-start-auto-installer")


async def handover(run):
    """Letzter Schritt: Ab hier übernimmt der Installer von Proxmox, das Setup ist weg."""
    await run("sync")
    await run("systemctl", "kexec")


async def clean(run):
    try:
        await run("umount", "-l", W)
    except Exception:
        pass
