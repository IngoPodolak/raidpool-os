#!/usr/bin/env python3
"""Ein Programm als Paket oder Snap laden oder entfernen. Läuft als Dienst mit Systemrechten: raidpool-paket@<Art>.<rein|raus>.<Name>.
Den Namen darf jeder Benutzer mit Verwaltungsrechten wählen, darum gilt hier: nur Programme aus dem Verzeichnis, nichts, was das System braucht."""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fassung import NAME, alle, files  # noqa: E402

ENV = {"DEBIAN_FRONTEND": "noninteractive", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin", "HOME": "/root", "LC_ALL": "C.UTF-8", "NEEDRESTART_MODE": "l"}
APT = ["apt-get", "-y", "-o", "DPkg::Lock::Timeout=600", "-o", "Dpkg::Options::=--force-confdef", "-o", "Dpkg::Options::=--force-confold"]
BRAUCHT = {"gnome-shell", "gdm3", "raidpool-os", "raidpool-linux", "network-manager", "gnome-control-center", "flatpak", "python3", "systemd", "sudo", "polkitd", "mutter-common"}
SNAPS = {"core", "core18", "core20", "core22", "core24", "snapd", "bare"}


def lauf(*c):
    r = subprocess.run(c, env=ENV, capture_output=True, text=True)
    if r.returncode:
        raise SystemExit((r.stderr or r.stdout).strip()[-400:])
    return r.stdout


def geht(args):
    """Vorher durchspielen: Verschwände dabei etwas, das der Laptop braucht, passiert nichts."""
    weg = set(re.findall(r"^(?:Remv|Purg) (\S+)", lauf(*APT, "-s", *args), re.M))
    if weg & BRAUCHT:
        raise SystemExit("Das würde entfernen, was der Laptop braucht: " + ", ".join(sorted(weg & BRAUCHT)))


def los(was):
    m = re.fullmatch(r"(apt|snap)\.(rein|raus)\.(.+)", was)
    if not m or not NAME.fullmatch(m[3]):
        raise SystemExit("Unbekannter Auftrag")
    art, wie, name = m.groups()
    if art == "apt":
        if name in BRAUCHT or name not in {x["pkg"] for x in alle(files())}:
            raise SystemExit("Dieses Programm steht nicht im Verzeichnis")
        args = ["install", name] if wie == "rein" else ["remove", name]
        geht(args)
        lauf(*APT, *args)
    elif name in SNAPS:
        raise SystemExit("Das gehört zum System")
    elif wie == "raus":
        lauf("snap", "remove", name)
    else:
        classic = "classic" in json.dumps([z for z in lauf("snap", "info", name).splitlines() if "latest/stable:" in z])
        lauf("snap", "install", name, *(["--classic"] if classic else []))


if __name__ == "__main__":
    if os.geteuid():
        raise SystemExit("Nur als Dienst")
    los(sys.argv[1])
