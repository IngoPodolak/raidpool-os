#!/usr/bin/env python3
"""Updates auf dem Laptop: Grundsystem, Linux-Programme, RAIDPool OS samt Startseite, Dateimanager, Avatar, WhatsApp und QuadCastSync.
Läuft als Dienst mit Systemrechten und ohne Eingaben von außen. „check“ sucht nur, „run“ installiert, „fresh“ gehört zur Erstinstallation."""
import hashlib
import json
import os
import re
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

LIST = Path("/var/lib/raidpool-os/updates.json")
STATE = Path("/run/raidpool-update.json")
CACHE = Path("/var/cache/raidpool-os")
ENV = {"DEBIAN_FRONTEND": "noninteractive", "PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "HOME": "/root", "LC_ALL": "C.UTF-8", "NEEDRESTART_MODE": "l"}
APT = ["apt-get", "-y", "-o", "DPkg::Lock::Timeout=600", "-o", "Dpkg::Options::=--force-confdef", "-o", "Dpkg::Options::=--force-confold"]
# Paket, Name, Repository, Dateiname. Alles liegt öffentlich bei GitHub, die Prüfsumme liefert GitHub mit
OWN = [("raidpool-os", "RAIDPool OS und Startseite", "IngoPodolak/raidpool-os", r"raidpool-os_[\w.+~-]+_all\.deb"),
       ("raidpool-linux", "RAIDPool Dateimanager", "IngoPodolak/RAIDPool", r"raidpool-linux_[\w.+~-]+_all\.deb"),
       ("avatar-desktop", "Avatar", "IngoPodolak/Avatar", r"Avatar-[\w.]+-linux\.deb"),
       ("whatsapp-linux", "WhatsApp", "IngoPodolak/Whatsapp-Linux", r"whatsapp-linux_(?:[\w.+~-]+_)?amd64\.deb"),
       ("quadcast-sync", "QuadCastSync", "IngoPodolak/quadcast-sync", r"quadcast-sync_[\w.+~-]+_all\.deb")]


def out(*c, ok=False):
    r = subprocess.run(c, capture_output=True, text=True, env=ENV)
    if r.returncode and ok:
        raise RuntimeError((r.stderr or r.stdout).strip()[-300:])
    return r.stdout if not r.returncode else ""


def write(path, d):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(d, ensure_ascii=False))
    tmp.chmod(0o644)
    tmp.replace(path)


def newer(a, b):
    return subprocess.run(["dpkg", "--compare-versions", a, "gt", b]).returncode == 0


def version(name):
    m = re.search(r"_([\w.+~-]+)_(?:all|amd64)\.deb$|Avatar-([\d.]+)-linux", name)
    return m and (m[1] or m[2])


def best(releases, pattern):
    """Höchste Version über alle Ausgaben. Entwürfe zählen nicht, Vorabversionen schon, solange RAIDPool OS selbst eine ist."""
    top = None
    for r in releases:
        for a in r.get("assets", []):
            if r.get("draft") or not re.fullmatch(pattern, a["name"]) or not (a.get("digest") or "").startswith("sha256:"):
                continue
            v = version(a["name"]) or r.get("tag_name", "").removeprefix("v")   # steht sie nicht im Dateinamen, zählt die der Ausgabe
            if v and (not top or newer(v, top["to"])):
                top = {"to": v, "url": a["browser_download_url"], "sum": a["digest"][7:], "file": a["name"]}
    return top


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "RAIDPool-OS"}), timeout=60) as r:
        return r.read()


def own():
    l = []
    for pkg, name, repo, pattern in OWN:
        have = out("dpkg-query", "-W", "-f", "${Status} ${Version}", pkg)
        if "ok installed" not in have:
            continue
        try:
            b = best(json.loads(get(f"https://api.github.com/repos/{repo}/releases?per_page=40")), pattern)
        except (OSError, ValueError, KeyError) as e:
            print(f"{name}: {e}", flush=True)
            continue
        if b and newer(b["to"], have.split()[-1]):
            l.append({"k": "own", "id": pkg, "n": name, "from": have.split()[-1], **b})
    return l


def fetch(x):
    data = get(x["url"])
    if hashlib.sha256(data).hexdigest() != x["sum"]:
        raise ValueError("Prüfsumme stimmt nicht")
    CACHE.mkdir(parents=True, exist_ok=True)
    f = CACHE / x["file"]
    f.write_bytes(data)
    try:
        out(*APT, "--no-remove", "install", str(f), ok=True)
    finally:
        f.unlink()


def fresh():
    """Bei der Installation: gleich die neueste Fassung holen. Der Stick hat eine ältere dabei, falls das nicht geht."""
    for x in own():
        fetch(x)
        print(f"{x['n']}: {x['from']} -> {x['to']}", flush=True)


def system(raw):
    """Ausgabe der Probe von apt-get: Paket, alte und neue Version."""
    return [{"k": "sys", "id": m[1], "n": m[1], "from": m[2], "to": m[3]} for m in re.finditer(r"^Inst (\S+) \[([^\]]+)\] \((\S+)", raw, re.M)]


def programs():
    l = []
    for x in out("flatpak", "remote-ls", "--system", "--updates", "--app", "--columns=application,name,version").splitlines():
        f = (x.split("\t") + ["", ""])[:3]
        if "." in f[0]:
            l.append({"k": "app", "id": f[0], "n": f[1] or f[0], "from": "", "to": f[2]})
    return l


def online():
    return subprocess.run(["nm-online", "-q", "-t", "25"]).returncode == 0


def check():
    if not online():
        return None
    out("apt-get", "update", "-q", "-o", "DPkg::Lock::Timeout=600")
    out("flatpak", "update", "--system", "--appstream", "-y", "--noninteractive")
    l = [*own(), *system(out("apt-get", "-s", "dist-upgrade")), *programs()]
    write(LIST, {"at": int(time.time()), "list": l})
    return l


def battery():
    p = Path("/sys/class/power_supply")
    low = [b for b in p.glob("BAT*") if (b / "status").read_text().strip() == "Discharging" and int((b / "capacity").read_text()) < 30]
    return bool(low)


def run():
    def step(t, n):
        write(STATE, {"state": "run", "text": t, "pct": n})
    bad = []

    def part(t, n, f):
        """Ein Teil darf fehlschlagen, ohne die übrigen aufzuhalten."""
        step(t, n)
        try:
            f()
        except Exception as e:
            print(f"{t}: {e}", flush=True)
            bad.append(t)
    if battery():
        return write(STATE, {"state": "bad", "text": "Der Akku ist zu leer. Bitte das Netzteil anschließen"})
    step("Suche Updates", 2)
    out("dpkg", "--configure", "-a")   # Rest eines unterbrochenen Laufs
    l = check()
    if l is None:
        return write(STATE, {"state": "bad", "text": "Keine Verbindung zum Internet"})
    if l and out("findmnt", "-no", "FSTYPE", "/").strip() == "btrfs":
        part("Stand merken", 6, lambda: out("python3", str(Path(__file__).with_name("stand.py")), "make", "Vor dem Update", ok=True))
    part("Grundsystem", 10, lambda: out(*APT, "dist-upgrade", ok=True))
    for i, x in enumerate(y for y in l if y["k"] == "own"):
        part(x["n"], 55 + i * 8, lambda x=x: fetch(x))
    if any(y["k"] == "app" for y in l):
        part("Programme", 82, lambda: out("flatpak", "update", "--system", "-y", "--noninteractive", ok=True))
    step("Prüfe das Ergebnis", 96)
    check()
    return write(STATE, {"state": "bad" if bad else "done", "text": "Nicht geklappt: " + ", ".join(bad) if bad else "Alles ist aktuell", "reboot": os.path.exists("/run/reboot-required")})


if __name__ == "__main__":
    if sys.argv[1:] == ["run"]:
        try:
            run()
        except Exception as e:
            write(STATE, {"state": "bad", "text": str(e)[:200]})
            raise
    elif sys.argv[1:] == ["fresh"]:
        fresh()
    else:
        check()
