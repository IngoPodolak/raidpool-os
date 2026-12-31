"""Installiert RAIDPool OS auf einen Laptop oder PC: Zorin OS vom Hersteller laden, prüfen, auspacken, eigene Pakete dazu."""
import asyncio
import glob
import hashlib
import json
import os
import re
import shlex

from . import net

T = "/target"
PKGS = "/usr/share/raidpool-setup/packages"
CLIENT = "http://localhost:8790/"   # Adresse der Startseite auf dem fertigen Gerät, für die gilt die Anmeldung
BASE = ["btrfs-progs", "fprintd", "libpam-fprintd", "python3-opencv", "mpv", "fonts-roboto", "console-setup", "kbd", "grub-efi-amd64-signed", "shim-signed", "cryptsetup-initramfs", "efibootmgr", "network-manager", "flatpak", "curl", "zstd",
        "language-pack-de", "language-pack-gnome-de", "hunspell-de-de", "linux-generic-hwe-24.04"]
WINDOWS = ["qemu-system-x86", "qemu-utils", "ovmf", "swtpm", "swtpm-tools", "libvirt-daemon-system", "libvirt-clients", "virt-viewer", "xorriso"]
# Aus der Grundlage: Chrome statt Brave, die ArtCraft-Suite statt LibreOffice
DROP = r"^(brave-.*|libreoffice.*)$"
LIVE = r"^(casper|ubiquity.*|ubuntu-desktop-bootstrap|calamares.*|live-boot.*|live-config.*)$"


def part(disk, n):
    return f"{disk}p{n}" if disk[-1].isdigit() else f"{disk}{n}"


async def fetch(run, step, base, dest):
    """Lädt die ISO von einem der offiziellen Spiegel weiter, wo sie abbrach, und vergleicht die Prüfsumme."""
    def line(x):
        if m := re.search(r"^\s*(\d+)\s", x):
            step(share=int(m[1]) / 100)
    last = None
    for m in base["mirrors"]:
        try:
            await run("curl", "-fL", "-C", "-", "--retry", "3", "--connect-timeout", "20", "--speed-limit", "50000", "--speed-time", "60", "-o", dest, m + base["file"], line=line)
        except Exception as e:   # nächster Spiegel
            last = ValueError("Der Download ist abgebrochen. Bitte die Internetverbindung prüfen und noch einmal versuchen")
            run.log(str(e))
            continue
        if run.dry:
            return
        h = hashlib.sha256()
        with open(dest, "rb") as fh:
            while b := fh.read(4 << 20):
                h.update(b)
        if h.hexdigest() == base["sha256"]:
            return
        os.unlink(dest)
        last = ValueError("Die geladene Datei ist beschädigt (Prüfsumme stimmt nicht)")
    raise last or ValueError("Kein Download-Server erreichbar")


def layers(names):
    """Schichten des Systems von unten nach oben. Ältere Abbilder haben eine einzige, neuere mehrere (minimal, minimal.standard …)."""
    names = [n for n in names if n.endswith(".squashfs")]
    if "filesystem.squashfs" in names:
        return ["filesystem.squashfs"]
    keep = [n for n in names if not re.search(r"(^|\.)(live|installer.*|enhanced-secureboot|no-languages|[a-z]{2}(_[A-Z]{2})?)\.squashfs$", n)]
    return sorted(keep, key=lambda n: (n.count("."), n))


async def unpack(run, step):
    await run("mkdir", "-p", "/run/rp/iso")
    await run("mount", "-o", "loop,ro", T + "/var/raidpool-base.iso", "/run/rp/iso")
    ls = ["filesystem.squashfs"] if run.dry else layers(os.listdir("/run/rp/iso/casper"))
    if not ls:
        raise ValueError("Das System-Abbild hat einen unbekannten Aufbau")

    def line(x):
        if m := re.search(r"(\d+)%", x):
            step(share=int(m[1]) / 100)
    if len(ls) == 1:
        await run("unsquashfs", "-f", "-percentage", "-d", T, "/run/rp/iso/casper/" + ls[0], line=line)
    else:
        dirs = []
        for i, n in enumerate(ls):
            await run("mkdir", "-p", f"/run/rp/l{i}")
            await run("mount", "-o", "loop,ro", "/run/rp/iso/casper/" + n, f"/run/rp/l{i}")
            dirs.insert(0, f"/run/rp/l{i}")
        await run("mkdir", "-p", "/run/rp/all")
        await run("mount", "-t", "overlay", "overlay", "-o", "lowerdir=" + ":".join(dirs), "/run/rp/all")
        await run("rsync", "-aHAX", "--info=progress2", "/run/rp/all/", T + "/", line=line)
        await run("umount", "/run/rp/all")
        for d in dirs:
            await run("umount", d)
    # Der Kernel liegt oft nur auf der ISO
    mods = [] if run.dry else sorted(os.listdir(T + "/lib/modules"))
    if mods and not glob.glob(T + "/boot/vmlinuz-*"):
        await run("cp", "/run/rp/iso/casper/vmlinuz", f"{T}/boot/vmlinuz-{mods[-1]}")
    await run("umount", "/run/rp/iso")


# Getrennte Bereiche: Beim Zurückgehen auf einen früheren Stand wechselt nur @, alles andere bleibt, wie es ist
SUBS = [("@", "/"), ("@home", "/home"), ("@log", "/var/log"), ("@swap", "/swap"), ("@windows", "/var/lib/raidpool-os/windows")]


def fstab(ids, crypt):
    root = "/dev/mapper/raidpool" if crypt else f"UUID={ids['root']}"
    opt = "noatime,compress=zstd:1,discard=async"
    subs = "".join(f"{root} {at} btrfs {opt},subvol={n} 0 0\n" for n, at in SUBS)
    return (f"# RAIDPool OS\n{subs}UUID={ids['boot']} /boot ext4 defaults,noatime 0 2\n"
            f"UUID={ids['efi']} /boot/efi vfat umask=0077 0 1\n/swap/swapfile none swap sw 0 0\n")


def webapp(a):
    """Streaming-Dienst als eigenes Programm: ein Fenster von Chrome ohne Adresszeile."""
    host, _, path = a["url"].split("://", 1)[1].partition("/")
    cls = f"chrome-{host}__{path.replace('/', '_')}-Default"   # so nennt Chrome das Fenster, daran erkennt die Leiste das Symbol
    return (f"[Desktop Entry]\nType=Application\nName={a['n']}\nExec=google-chrome-stable --app={a['url']}\n"
            f"Icon=raidpool-web\nStartupWMClass={cls}\nCategories={'Network' if a['g'] == 'Internet' else 'AudioVideo'};\nX-RAIDPool-Icon={a['i']}\nX-RAIDPool-Color={a['c']}\n")


async def install(p, run, step, catalog):
    disk, crypt, pw = p["disk"], p["crypt"], p["password"]
    e, b, r = (part(disk, n) for n in (1, 2, 3))

    async def inside(*cmd, **k):
        return await run("chroot", T, "/usr/bin/env", "DEBIAN_FRONTEND=noninteractive", "PATH=/usr/sbin:/usr/bin:/sbin:/bin", *cmd, **k)

    step("disk", "Datenträger vorbereiten")
    await run("wipefs", "-a", disk)
    await run("sgdisk", "--zap-all", disk)
    await run("sgdisk", "-n1:0:+1G", "-t1:ef00", "-c1:EFI", "-n2:0:+2G", "-t2:8300", "-c2:boot", "-n3:0:0", "-t3:" + ("8309" if crypt else "8304"), "-c3:RAIDPoolOS", disk)
    await run("partprobe", disk, ok=(0, 1))
    await run("udevadm", "settle")
    await run("mkfs.vfat", "-F32", "-n", "RPEFI", e)
    await run("mkfs.ext4", "-qF", "-L", "rpboot", b)
    root = r
    if crypt:
        await run("cryptsetup", "luksFormat", "--type", "luks2", "--batch-mode", "--key-file", "-", r, data=pw)
        await run("cryptsetup", "open", "--allow-discards", "--key-file", "-", r, "raidpool", data=pw)
        root = "/dev/mapper/raidpool"
    await run("mkfs.btrfs", "-qf", "-L", "raidpool", root)
    await run("mkdir", "-p", T)
    await run("mount", root, T)
    for n, _ in SUBS:
        await run("btrfs", "subvolume", "create", f"{T}/{n}")
    await run("mkdir", "-m", "700", T + "/@stand")
    await run("chattr", "+C", T + "/@windows", T + "/@swap")
    await run("umount", T)
    for n, at in SUBS:
        await run("mkdir", "-p", T + at)
        await run("mount", "-o", f"noatime,compress=zstd:1,subvol={n}", root, T + at)
    await run("mkdir", "-p", T + "/boot")
    await run("mount", b, T + "/boot")
    await run("mkdir", "-p", T + "/boot/efi")
    await run("mount", e, T + "/boot/efi")

    win = asyncio.create_task(windows(run)) if p.get("windows") else None   # lädt neben allem anderen her

    step("load", "System laden", catalog["base"]["name"])
    await fetch(run, step, catalog["base"], T + "/var/raidpool-base.iso")
    step("unpack", "System auspacken")
    await unpack(run, step)

    step("configure", "System einrichten")
    ids = {k: (await run("blkid", "-s", "UUID", "-o", "value", d)).strip() or k for k, d in (("efi", e), ("boot", b), ("root", r))}
    run.write(T + "/etc/fstab", fstab(ids, crypt))
    if crypt:
        run.write(T + "/etc/crypttab", f"raidpool UUID={ids['root']} none luks,discard\n")
    run.write(T + "/etc/hostname", p["host"] + "\n")
    run.write(T + "/etc/hosts", f"127.0.0.1 localhost\n127.0.1.1 {p['host']}\n::1 localhost ip6-localhost ip6-loopback\n")
    run.write(T + "/etc/default/locale", "LANG=de_DE.UTF-8\n")
    run.write(T + "/etc/default/keyboard", 'XKBMODEL="pc105"\nXKBLAYOUT="de"\nXKBVARIANT=""\nXKBOPTIONS=""\nBACKSPACE="guess"\n')
    run.write(T + "/etc/timezone", "Europe/Berlin\n")
    await run("ln", "-sf", "/usr/share/zoneinfo/Europe/Berlin", T + "/etc/localtime")
    await run("rm", "-f", T + "/etc/resolv.conf", T + "/etc/machine-id")
    run.write(T + "/etc/machine-id", "")
    await run("cp", "-L", "/etc/resolv.conf", T + "/etc/resolv.conf")
    for d in ("dev", "dev/pts", "proc", "sys", "run"):
        await run("mount", "--bind", "/" + d, f"{T}/{d}")
    await run("mount", "--bind", "/sys/firmware/efi/efivars", T + "/sys/firmware/efi/efivars", ok=(0, 32))
    await inside("locale-gen", "de_DE.UTF-8")
    await run("btrfs", "filesystem", "mkswapfile", "--size", "4g", T + "/swap/swapfile")

    if wlan := net.saved():   # der Laptop kennt das Heim-WLAN dann schon
        run.write(T + "/etc/NetworkManager/system-connections/raidpool-wlan.nmconnection", wlan, 0o600)

    # Die Begrüßungstour der Grundlage passt nicht zur eigenen Oberfläche
    tour = "zorin-gnome-tour-autostart.desktop"
    await run("rm", "-f", f"{T}/etc/skel/.config/autostart/{tour}", f"{T}/usr/share/gnome/autostart/{tour}")
    run.write(f"{T}/etc/xdg/autostart/{tour}", "[Desktop Entry]\nType=Application\nName=Tour\nExec=true\nHidden=true\n")

    # Benutzer
    await inside("useradd", "-m", "-s", "/bin/bash", "-c", p["name"], "-G", "sudo,adm,dip,plugdev", p["user"])
    await inside("chpasswd", data=f"{p['user']}:{pw}\n")
    await inside("passwd", "-l", "root")

    step("packages", "RAIDPool und Programme installieren")
    installed = (await inside("dpkg-query", "-W", "-f", "${Package}\\n")).split()
    if live := [x for x in installed if re.match(LIVE, x) or re.match(DROP, x)]:
        await inside("apt-get", "purge", "-y", *live)
    # Der Schlüssel von Brave ist damit weg. Seine Paketquelle muss mit, sonst bricht die nächste Suche ab
    await inside("sh", "-c", "grep -lis brave /etc/apt/sources.list.d/* | xargs -r rm -f")
    await inside("apt-get", "update")
    await inside("apt-get", "install", "-y", *BASE)
    step(note="Aktualisierungen")
    await inside("apt-get", "-y", "-o", "Dpkg::Options::=--force-confold", "dist-upgrade")
    await run("mkdir", "-p", T + "/var/cache/raidpool-debs")
    debs = ["raidpool-os.deb"] if run.dry else sorted(os.path.basename(x) for x in glob.glob(PKGS + "/*.deb"))
    for d in debs:
        await run("cp", f"{PKGS}/{d}", f"{T}/var/cache/raidpool-debs/{d}")
    await inside("apt-get", "install", "-y", *["/var/cache/raidpool-debs/" + d for d in debs])
    step(note="Neueste Startseite")
    try:
        await inside("python3", "/usr/lib/raidpool-os/lib/update.py", "fresh")
    except Exception as x:   # dann bleibt die Fassung vom Stick, die Updates holen es nach
        run.log(f"Neueste Startseite: {x}")
    # Programmverzeichnis gleich mitnehmen, damit der Marktplatz auch ohne Internet etwas zeigt
    step(note="Programmverzeichnis")
    try:
        await inside("flatpak", "remote-add", "--system", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo")
        await inside("flatpak", "update", "--system", "--appstream", "-y", "--noninteractive")
    except Exception as x:
        run.log(f"Programmverzeichnis: {x}")
    if p.get("windows"):
        await inside("apt-get", "install", "-y", *WINDOWS)
        await inside("usermod", "-aG", "libvirt,kvm", p["user"])
    # Einzelne Programme dürfen fehlschlagen, sie werden beim ersten Start nachgeholt
    left, apps = [], p["apps"]
    if any(a["how"] == "web" for a in apps) and not any(a["id"] == "chrome" for a in apps):
        apps = [next(a for a in catalog["desktop"] if a["id"] == "chrome"), *apps]
    for a in apps:
        step(note=a["n"])
        if a["how"] == "web":
            run.write(f"{T}/usr/share/applications/raidpool-web-{a['id']}.desktop", webapp(a))
        elif a["how"] == "apt":
            try:
                await inside("apt-get", "install", "-y", *a["pkg"])
            except Exception as x:
                run.log(f"{a['n']}: {x}")
                left.append(a["id"])
        else:
            left.append(a["id"])
    run.write(T + "/etc/raidpool-os/pending.json", json.dumps({"apps": [a for a in apps if a["id"] in left]}, ensure_ascii=False))
    ha = p.get("ha") or {}
    run.write(T + "/etc/raidpool-os/config.json", json.dumps({"ha": ha.get("url", ""), "windows": p.get("windows"), "name": p["name"], "users": {p["user"]: ha.get("user", "")}}, ensure_ascii=False))
    if ha.get("refresh"):   # einmalige Übergabe der Anmeldung an die Startseite, dort verschlüsselt abgelegt und hier gelöscht
        path = f"/home/{p['user']}/.local/share/raidpool-os/enroll.json"
        run.write(T + path, json.dumps({"refresh": ha["refresh"]}), 0o600)
        await inside("chown", "-R", f"{p['user']}:{p['user']}", f"/home/{p['user']}/.local")
    run.write(T + f"/var/lib/AccountsService/users/{p['user']}", "[User]\nSession=raidpool\nLanguages=de_DE.UTF-8;\nSystemAccount=false\n", 0o600)

    step("boot", "Startvorgang einrichten")
    run.write(T + "/etc/default/grub.d/90-raidpool.cfg", 'GRUB_DISTRIBUTOR="RAIDPool OS"\nGRUB_TIMEOUT_STYLE=hidden\nGRUB_TIMEOUT=0\nGRUB_DISABLE_OS_PROBER=true\nGRUB_CMDLINE_LINUX_DEFAULT="quiet splash"\n')
    # Ohne das gilt beim Entsperren der Festplatte die US-Belegung der Grundlage, obwohl „de“ dort steht
    await inside("setupcon", "--save-only", "--force")
    await inside("update-initramfs", "-u", "-k", "all")
    await inside("grub-install", "--target=x86_64-efi", "--efi-directory=/boot/efi", "--bootloader-id=ubuntu", "--uefi-secure-boot", "--recheck")
    # Zweiter Startweg für Rechner, die den Eintrag im UEFI vergessen
    await inside("grub-install", "--target=x86_64-efi", "--efi-directory=/boot/efi", "--uefi-secure-boot", "--removable", "--no-nvram")
    await inside("update-grub")
    if win:
        step("windows", "Windows 11 laden", "Fast fertig")
        t = 0
        while not win.done() and t < 45 * 60:
            pct = share()
            step(note=f"{pct} % von rund 7 GB", share=pct / 100)
            await asyncio.wait({win}, timeout=2)
            t += 2
        await stop(run, win)
        run.write(WIN + "/auto", "")   # beim ersten Start geht es im Hintergrund weiter
    await finish(run, crypt)


WIN = T + "/var/lib/raidpool-os/windows"
LOADER = "/usr/share/raidpool-setup/windows.py"


async def windows(run):
    """Windows direkt bei Microsoft laden. Klappt das nicht, holt es der fertige Laptop nach."""
    for _ in range(3):
        try:
            return await run("env", "RPOS_WINDOWS=" + WIN, "python3", LOADER, "load")
        except Exception as x:
            run.log(f"Windows 11: {x}")
            await asyncio.sleep(0 if run.dry else 5)


def share():
    try:
        with open(WIN + "/state.json") as fh:
            return int(json.load(fh).get("pct", 0))
    except (OSError, ValueError):
        return 0


async def stop(run, win):
    """Der Download darf den Datenträger beim Aushängen nicht mehr benutzen. Ein angefangener geht später weiter."""
    win.cancel()
    await asyncio.gather(win, return_exceptions=True)
    await run("pkill", "-f", LOADER, ok=(0, 1))


async def finish(run, crypt):
    await run("rm", "-rf", T + "/var/raidpool-base.iso", T + "/var/cache/raidpool-debs")
    await run("ln", "-sf", "../run/systemd/resolve/stub-resolv.conf", T + "/etc/resolv.conf")
    await run("sync")
    await run("umount", "-R", "-l", T)
    if crypt:
        await run("cryptsetup", "close", "raidpool", ok=(0, 4, 5))


async def clean(run):
    """Nach einem Fehler aufräumen, damit ein neuer Versuch sauber beginnt."""
    for c in (["pkill", "-f", LOADER], ["umount", "-R", "-l", T], ["umount", "-R", "-l", "/run/rp/all"], ["umount", "-l", "/run/rp/iso"], ["cryptsetup", "close", "raidpool"]):
        try:
            await run(*c)
        except Exception:
            pass


def shown(cmd):
    return shlex.join(cmd)
