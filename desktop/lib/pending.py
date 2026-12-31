#!/usr/bin/env python3
"""Holt beim ersten Start die Programme nach, die nicht aus der Paketquelle kommen. Was fehlschlägt, versucht der nächste Start erneut."""
import grp
import hashlib
import json
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

LIST = Path("/etc/raidpool-os/pending.json")
KEY, SRC = Path("/usr/share/keyrings/google-chrome.asc"), Path("/etc/apt/sources.list.d/google-chrome.list")


WAIT, WEB = ["-o", "DPkg::Lock::Timeout=1800"], Path("/usr/share/applications/raidpool-web-whatsapp.desktop")


def run(*c):
    subprocess.run(c, check=True, env={"DEBIAN_FRONTEND": "noninteractive", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root"})


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "RAIDPool-OS"}), timeout=60) as r:
        return r.read()


def chrome(_):
    KEY.write_bytes(get("https://dl.google.com/linux/linux_signing_key.pub"))
    SRC.write_text(f"deb [arch=amd64 signed-by={KEY}] https://dl.google.com/linux/chrome/deb/ stable main\n")
    run("apt-get", *WAIT, "update", "-q")
    run("apt-get", *WAIT, "install", "-yq", "google-chrome-stable")


CLAUDE = Path("/usr/share/keyrings/claude-desktop-archive-keyring.asc")
FINGER = "31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE"   # aus der Anleitung von Anthropic


def claude(_):
    """Claude Desktop aus der Paketquelle von Anthropic. Neue Fassungen kommen danach mit den Updates."""
    data = get("https://downloads.claude.ai/claude-desktop/key.asc")
    r = subprocess.run(["gpg", "--batch", "--with-colons", "--show-keys"], input=data, capture_output=True, env={"PATH": "/usr/bin:/bin", "HOME": "/root"}).stdout.decode()
    if re.findall(r"^pub:.*\n(?:fpr:+([0-9A-F]+):)", r, re.M) != [FINGER]:
        raise ValueError("Der Schlüssel von Anthropic stimmt nicht")
    CLAUDE.write_bytes(data)
    Path("/etc/apt/sources.list.d/claude-desktop.list").write_text(f"deb [arch=amd64,arm64 signed-by={CLAUDE}] https://downloads.claude.ai/claude-desktop/apt/stable stable main\n")
    run("apt-get", *WAIT, "update", "-q")
    run("apt-get", *WAIT, "install", "-yq", "claude-desktop")
    for u in grp.getgrnam("sudo").gr_mem:   # für lange Aufgaben startet Claude eine abgeschottete Maschine
        run("usermod", "-aG", "kvm", u)


def finger(_):
    """Treiber für den Fingerabdruckleser, passend zu dem, was im Gerät steckt."""
    import geraete
    pkg = sorted({x["pkg"] for x in geraete.fingers() if x["pkg"]})
    if not pkg:
        raise ValueError("Für diesen Leser ist kein Treiber bekannt")
    run("add-apt-repository", "-y", geraete.SOURCE)
    run("apt-get", *WAIT, "update", "-q")
    run("apt-get", *WAIT, "install", "-yq", "fprintd", "libpam-fprintd", *pkg)
    subprocess.run(["systemctl", "try-restart", "fprintd.service"], check=False)


def asset(rel, pattern):
    a = next(x for x in rel["assets"] if re.search(pattern, x["name"]))
    return a["browser_download_url"], (a.get("digest") or "").removeprefix("sha256:")


def github(repo, pattern):
    url, digest = asset(json.loads(get(f"https://api.github.com/repos/{repo}/releases/latest")), pattern)
    data = get(url)
    if not digest or hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"Prüfsumme von {repo} fehlt oder stimmt nicht")
    f = Path("/var/cache/raidpool-os-paket.deb")
    f.write_bytes(data)
    run("apt-get", *WAIT, "install", "-yq", str(f))
    f.unlink()


def artcraft(_):
    github("storytold/craft-launcher", r"linux-x86_64\.deb$")


def avatar(_):
    github("IngoPodolak/Avatar", r"linux\.deb$")


def whatsapp(_):
    github("IngoPodolak/Whatsapp-Linux", r"^whatsapp-linux.*_amd64\.deb$")


def craft(a):
    """Programm der ArtCraft-Suite. Updates bietet später der ArtCraft Launcher an."""
    if not re.fullmatch(r"[a-z]+", a["id"]):
        raise ValueError("Unbekanntes Programm")
    github("storytold/" + a["id"], rf"^{a['id']}-[\d.]+-linux-x86_64\.deb$")


def brave(_):
    """Chrome ist der Browser. Brave aus der Grundlage geht erst, wenn Chrome da ist."""
    if not Path("/usr/bin/google-chrome-stable").exists():
        chrome(_)
    purge(r"brave-.*")
    sources("brave")


def sources(word):
    """Paketquelle eines entfernten Programms löschen. Ohne ihren Schlüssel schlägt sonst jede Suche nach Updates fehl."""
    for f in Path("/etc/apt/sources.list.d").glob("*"):
        if f.is_file() and word in f.read_text(errors="replace").lower():
            f.unlink()


def purge(pattern):
    r = subprocess.run(["dpkg-query", "-W", "-f", "${Package}\n"], capture_output=True, text=True).stdout.split()
    if l := [x for x in r if re.fullmatch(pattern, x)]:
        gone = set(re.findall(r"^(?:Remv|Purg) (\S+)", subprocess.run(["apt-get", "-s", "purge", *l], capture_output=True, text=True).stdout, re.M))
        if gone & {"gnome-shell", "gdm3", "raidpool-os", "network-manager", "google-chrome-stable"}:
            raise ValueError("Entfernen würde das System beschädigen")
        run("apt-get", *WAIT, "purge", "-yq", *l)


def swap(a):
    """WhatsApp im Browserfenster durch die eigene App ersetzen."""
    whatsapp(a)
    WEB.unlink(missing_ok=True)


def flatpak(a):
    run("flatpak", "remote-add", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo")
    run("flatpak", "install", "-y", "--noninteractive", "flathub", *a["pkg"])


def apt(a):
    run("apt-get", *WAIT, "install", "-yq", *a["pkg"])


def machines(a):
    """Technik für virtuelle Maschinen nachladen. Danach darf der Benutzer des Geräts sie bedienen."""
    run("apt-get", *WAIT, "update", "-q")
    apt(a)
    for u in json.loads(Path("/etc/raidpool-os/config.json").read_text())["users"]:
        run("usermod", "-aG", "libvirt,kvm", u)
    run("systemd-tmpfiles", "--create", "raidpool-windows.conf")


HOW = {"vms": machines, "chrome": chrome, "artcraft": artcraft, "avatar": avatar, "whatsapp": whatsapp, "craft": craft, "brave": brave, "claude": claude, "finger": finger, "swap": swap, "flatpak": flatpak, "apt": apt}


def migrate():
    """Nach einem Update aus älteren Fassungen: vormerken, was dort noch fehlte. Der Dienst erledigt es danach."""
    try:
        l = json.loads(LIST.read_text())["apps"]
    except (OSError, ValueError, KeyError):
        l = []
    have = {a["id"] for a in l}
    if "brave" not in have:
        l.append({"id": "brave", "n": "Chrome statt Brave", "how": "brave"})
    if WEB.exists() and "whatsapp" not in have:
        l.append({"id": "whatsapp", "n": "WhatsApp", "how": "swap"})
    LIST.write_text(json.dumps({"apps": l}, ensure_ascii=False))


ADD = {"claude": {"id": "claude", "n": "Claude", "how": "claude"}, "finger": {"id": "finger", "n": "Treiber für den Fingerabdruckleser", "how": "finger"},
       "vms": {"id": "vms", "n": "Virtuelle Maschinen", "how": "vms", "pkg": ["qemu-system-x86", "qemu-utils", "ovmf", "swtpm", "swtpm-tools", "libvirt-daemon-system", "libvirt-clients", "virt-viewer", "xorriso"]}}   # nur das lässt sich vom Marktplatz aus starten


def add(i):
    a, f = ADD[i], Path(f"/run/raidpool-add-{i}.json")
    f.write_text('{"state": "run"}')
    try:
        HOW[a["how"]](a)
    except BaseException:
        f.write_text('{"state": "bad"}')
        raise
    f.unlink()


def main():
    left = []
    for a in json.loads(LIST.read_text())["apps"]:
        try:
            HOW[a["how"]](a)
        except Exception as e:
            print(f"{a['n']}: {e}", flush=True)
            left.append(a)
    if left:
        LIST.write_text(json.dumps({"apps": left}, ensure_ascii=False))
        raise SystemExit(1)
    LIST.unlink()


if __name__ == "__main__":
    migrate() if sys.argv[1:] == ["migrate"] else add(sys.argv[2]) if sys.argv[1:2] == ["add"] else main()
