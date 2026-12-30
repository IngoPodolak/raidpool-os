#!/usr/bin/env python3
"""Holt beim ersten Start die Programme nach, die nicht aus der Paketquelle kommen. Was fehlschlägt, versucht der nächste Start erneut."""
import hashlib
import json
import re
import subprocess
import urllib.request
from pathlib import Path

LIST = Path("/etc/raidpool-os/pending.json")
KEY, SRC = Path("/usr/share/keyrings/google-chrome.asc"), Path("/etc/apt/sources.list.d/google-chrome.list")


def run(*c):
    subprocess.run(c, check=True, env={"DEBIAN_FRONTEND": "noninteractive", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root"})


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "RAIDPool-OS"}), timeout=60) as r:
        return r.read()


def chrome(_):
    KEY.write_bytes(get("https://dl.google.com/linux/linux_signing_key.pub"))
    SRC.write_text(f"deb [arch=amd64 signed-by={KEY}] https://dl.google.com/linux/chrome/deb/ stable main\n")
    run("apt-get", "update", "-q")
    run("apt-get", "install", "-yq", "google-chrome-stable")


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
    run("apt-get", "install", "-yq", str(f))
    f.unlink()


def artcraft(_):
    github("storytold/craft-launcher", r"linux-x86_64\.deb$")


def avatar(_):
    github("IngoPodolak/Avatar", r"linux\.deb$")


def whatsapp(_):
    github("IngoPodolak/Whatsapp-Linux", r"^whatsapp-linux.*_amd64\.deb$")


def flatpak(a):
    run("flatpak", "remote-add", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo")
    run("flatpak", "install", "-y", "--noninteractive", "flathub", *a["pkg"])


def apt(a):
    run("apt-get", "install", "-yq", *a["pkg"])


HOW = {"chrome": chrome, "artcraft": artcraft, "avatar": avatar, "whatsapp": whatsapp, "flatpak": flatpak, "apt": apt}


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
    main()
