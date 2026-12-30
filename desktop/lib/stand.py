#!/usr/bin/python3
"""Zurück zum vorigen Stand. Vor jedem Update merkt sich der Laptop das ganze System, eigene Dateien (/home) bleiben immer unberührt.
make WARUM: Stand merken · back KENNUNG: beim Neustart dorthin zurück · done: nach der Rückkehr aufräumen (Dienst beim Start)
Die Rückkehr selbst macht das Startabbild (initramfs-stand), sie klappt also auch, wenn das System nicht mehr hochkommt."""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

TOP, BOOT, KEEP = Path("/run/raidpool-top"), Path("/boot"), 4
STANDS = BOOT / "stand"
ID = r"\d{8}-\d{6}"


def out(*c):
    r = subprocess.run(c, capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(f"{c[0]}: {(r.stderr or r.stdout).strip()[-300:]}")
    return r.stdout.strip()


def top():
    """Die oberste Ebene der Festplatte, darin liegen @ (System), @home und die Stände."""
    if out("findmnt", "-no", "FSTYPE", "/") != "btrfs":
        raise SystemExit("Dieses System wurde ohne Stände eingerichtet")
    dev = out("findmnt", "-no", "SOURCE", "/").split("[")[0]
    TOP.mkdir(exist_ok=True)
    if not os.path.ismount(TOP):
        out("mount", "-t", "btrfs", "-o", "subvolid=5", dev, str(TOP))
    (TOP / "@stand").mkdir(mode=0o700, exist_ok=True)
    return dev


def kernel(tree):
    """Neuester Kern, der in diesem System vollständig ist."""
    l = [m.name for m in (tree / "lib/modules").iterdir() if (BOOT / f"vmlinuz-{m.name}").exists() and (BOOT / f"initrd.img-{m.name}").exists()]
    return out("bash", "-c", 'printf "%s\\n" "$@" | sort -V | tail -1', "-", *l)


def stands():
    l = []
    for f in STANDS.glob("*/info.json"):
        try:
            l.append(json.loads(f.read_text()))
        except (OSError, ValueError):
            continue
    return sorted(l, key=lambda x: x["id"], reverse=True)


def menu(dev):
    """Einträge im Startmenü. Es zeigt sich mit Esc und nach einem misslungenen Start von selbst."""
    root = dev if dev.startswith("/dev/mapper/") else "UUID=" + out("blkid", "-s", "UUID", "-o", "value", dev)
    uuid = out("findmnt", "-no", "UUID", str(BOOT))
    t = "".join(f"""menuentry 'Zurück zum Stand vom {time.strftime('%d.%m.%Y, %H:%M', time.localtime(x['at']))} Uhr' --id 'stand-{x['id']}' {{
  insmod gzio
  insmod part_gpt
  insmod ext2
  search --no-floppy --fs-uuid --set=root {uuid}
  linux /stand/{x['id']}/vmlinuz root={root} ro rootflags=subvol=@ quiet splash raidpool.stand={x['id']}
  initrd /stand/{x['id']}/initrd.img
}}
""" for x in stands())
    f = BOOT / "grub/custom.cfg"
    f.with_suffix(".neu").write_text(t)
    f.with_suffix(".neu").replace(f)


def drop(i):
    shutil.rmtree(STANDS / i, ignore_errors=True)
    if (TOP / "@stand" / i).exists():
        out("btrfs", "subvolume", "delete", str(TOP / "@stand" / i))


def register(i, tree, why, at):
    """Kern und Startabbild dazulegen. Als zweiter Name derselben Datei kostet das keinen Platz."""
    k, d = kernel(tree), STANDS / i
    d.mkdir(parents=True, exist_ok=True)
    for a, b in (("vmlinuz-", "vmlinuz"), ("initrd.img-", "initrd.img")):
        (d / b).unlink(missing_ok=True)
        os.link(os.path.realpath(BOOT / (a + k)), d / b)
    v = tree / "usr/lib/raidpool-os/version"
    (d / "info.json").write_text(json.dumps({"id": i, "at": at, "why": why, "kernel": k, "v": v.read_text().strip() if v.exists() else ""}, ensure_ascii=False))


def make(why):
    dev = top()
    now = int(time.time())
    i = time.strftime("%Y%m%d-%H%M%S", time.localtime(now))
    out("btrfs", "subvolume", "snapshot", "-r", "/", str(TOP / "@stand" / i))
    try:
        register(i, Path("/"), why, now)
    except Exception:
        drop(i)
        raise
    s = os.statvfs("/")
    tight = s.f_bavail / s.f_blocks < 0.1
    for x in stands()[2 if tight else KEEP:]:
        drop(x["id"])
    menu(dev)
    print(i)


def back(i):
    if not re.fullmatch(ID, i) or not (STANDS / i / "info.json").exists():
        raise SystemExit("Diesen Stand gibt es nicht mehr")
    out("grub-reboot", "stand-" + i)
    out("systemctl", "reboot")


def done():
    """Das Startabbild hat @ schon ausgetauscht. Jetzt den bisherigen Stand aufheben und die Kerne passend machen."""
    dev = top()
    m = re.search(rf"raidpool\.stand=({ID})\b", Path("/proc/cmdline").read_text())
    for x in sorted(TOP.glob("@vorher.*")):
        at = int(x.name.split(".")[1])
        i = time.strftime("%Y%m%d-%H%M%S", time.localtime(at))
        x.rename(TOP / "@stand" / i)
        try:
            register(i, TOP / "@stand" / i, "Vor dem Zurückgehen", at)
        except Exception as e:   # ohne Kern lässt er sich nicht starten
            print(e, flush=True)
            drop(i)
    if m and (STANDS / m[1] / "info.json").exists():
        k = json.loads((STANDS / m[1] / "info.json").read_text())["kernel"]
        for a, b in (("vmlinuz-", "vmlinuz"), ("initrd.img-", "initrd.img")):
            if not (BOOT / (a + k)).exists():
                os.link(STANDS / m[1] / b, BOOT / (a + k))
    have = {x.name for x in Path("/lib/modules").iterdir()}
    for f in BOOT.glob("vmlinuz-*"):
        if (k := f.name.removeprefix("vmlinuz-")) not in have:
            for a in ("vmlinuz-", "initrd.img-", "config-", "System.map-"):
                (BOOT / (a + k)).unlink(missing_ok=True)
    for x in stands()[KEEP + 1:]:
        drop(x["id"])
    menu(dev)
    out("update-grub")
    Path("/var/lib/raidpool-os/updates.json").unlink(missing_ok=True)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["make"]:
        make(" ".join(a[1:]) or "Von Hand")
    elif a[:1] == ["back"] and len(a) == 2:
        back(a[1])
    elif a == ["done"]:
        done()
    else:
        print(json.dumps(stands(), ensure_ascii=False))
