#!/usr/bin/env python3
"""Windows 11 als Maschine in RAIDPool OS (KVM, dieselbe Technik wie bei Proxmox). Befehle: status, install, start, stop.
„load“ lädt nur das Abbild (schon während des Setups), „auto“ lädt und beginnt die Installation im Hintergrund."""
import fcntl
import getpass
import json
import os
import pwd
import re
import shutil
import subprocess
import sys
import time
import urllib.request
import uuid
from pathlib import Path
from urllib.parse import urlsplit
from xml.sax.saxutils import escape

from start import start as launch  # eigener Bereich, sonst endet das Fenster mit diesem Befehl

VM, URI = "raidpool-windows", "qemu:///system"
DIR = Path(os.environ.get("RPOS_WINDOWS", "/var/lib/raidpool-os/windows"))
BOOT = 40 << 20   # so viel liest erst die Einrichtung vom Abbild, der Startbildschirm davor viel weniger
ISO, STATE = DIR / "Windows11.iso", DIR / "state.json"
PAGE = "https://www.microsoft.com/de-de/software-download/windows11"
AGENT = "Mozilla/5.0 (X11; Linux x86_64; rv:140.0) Gecko/20100101 Firefox/140.0"


def virsh(*a, ok=True):
    r = subprocess.run(["virsh", "-c", URI, *a], capture_output=True, text=True)
    if r.returncode and ok:
        raise RuntimeError(r.stderr.strip()[-300:])
    return r.stdout.strip() if not r.returncode else ""


def state(**k):
    DIR.mkdir(parents=True, exist_ok=True)
    tmp = STATE.with_suffix(".tmp")
    tmp.write_text(json.dumps(k))
    tmp.replace(STATE)


def status():
    try:
        cfg = json.loads(Path("/etc/raidpool-os/config.json").read_text())
    except (OSError, ValueError):
        cfg = {}
    if not Path("/usr/bin/virsh").exists() or not cfg.get("windows"):
        return {"state": "off"}
    s = virsh("domstate", VM, ok=False)
    if s:
        r = {"state": "running" if s == "running" else "ready"}
        try:   # die Größe auf der Festplatte verrät, wie weit die Einrichtung ist
            gb = (DIR / "windows.qcow2").stat().st_blocks * 512 / 1e9
        except OSError:
            return r
        if gb < 1:
            r["note"] = "Wartet auf dich: Lizenz eingeben und Bedingungen bestätigen" if s == "running" else "Noch nicht eingerichtet: öffnen, dann beginnt die Einrichtung"
            try:
                r["note"] = json.loads(STATE.read_text()).get("note") or r["note"]
            except (OSError, ValueError):
                pass
        elif gb < 9 and s == "running":
            r["note"] = "Richtet sich ein"
        return r
    try:
        d = json.loads(STATE.read_text())
        if d.get("state") == "load" and time.time() - STATE.stat().st_mtime > 180:
            d = {"state": "none", "note": "Der Download wurde unterbrochen"}
        return d
    except (OSError, ValueError):
        return {"state": "none"}


def get(url, **h):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT, **h}), timeout=30) as r:
        return r.read().decode(errors="replace")


def choose(skus, links=None):
    """Sprache Deutsch und die 64-Bit-Fassung aus den Antworten von Microsoft heraussuchen."""
    if links is None:
        return next(str(x["Id"]) for x in skus["Skus"] if x["Language"] == "German")
    for x in links["ProductDownloadOptions"]:
        u = urlsplit(x["Uri"])
        if "x64" in u.path.lower() and u.scheme == "https" and (u.hostname or "").endswith(".microsoft.com"):
            return x["Uri"]
    raise LookupError("Microsoft bietet gerade keinen Download an")


def find_link():
    """Derselbe Weg wie im Browser: Ausgabe und Sprache wählen, dann gibt Microsoft einen Link für 24 Stunden heraus."""
    api, prof, sid = "https://www.microsoft.com/software-download-connector/api/", "606624d44113", str(uuid.uuid4())
    edition = re.search(r'<option value="(\d+)">\s*Windows 11', get(PAGE.replace("de-de", "en-us")))[1]
    get(f"https://vlscppe.microsoft.com/tags?org_id=y6jn8c31&session_id={sid}")
    sku = choose(json.loads(get(f"{api}getskuinformationbyproductedition?profile={prof}&productEditionId={edition}&SKU=undefined&friendlyFileName=undefined&Locale=en-US&sessionID={sid}")))
    return choose(None, json.loads(get(f"{api}GetProductDownloadLinksBySku?profile={prof}&productEditionId=undefined&SKU={sku}&friendlyFileName=undefined&Locale=en-US&sessionID={sid}", Referer=PAGE)))


def own_iso():
    """Ein selbst geladenes Abbild aus dem Ordner Downloads."""
    names = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip()
    l = [f for f in Path(names or Path.home() / "Downloads").glob("*.iso") if re.match(r"win(dows)?[ _-]?11", f.name, re.I) and f.stat().st_size > 4e9]
    return max(l, key=lambda f: f.stat().st_mtime, default=None)


def fetch(quiet=False):
    if not quiet and (f := own_iso()):
        state(state="load", pct=99, note="Abbild aus Downloads wird übernommen")
        part = ISO.with_suffix(".kopie")
        subprocess.run(["cp", "--reflink=auto", f, part], check=True)
        part.replace(ISO)
        return True
    try:
        url = find_link()
    except Exception as e:
        print(e, file=sys.stderr)
        state(state="none", note="Bitte „Windows 11 (x64) Deutsch“ im Browser laden, danach hier noch einmal auf Installieren")
        if not quiet:
            launch("xdg-open", PAGE)
        return False
    part = ISO.with_suffix(".part")   # nach einem Abbruch oder Neustart geht es an derselben Stelle weiter
    got = part.stat().st_size if part.exists() else 0
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT, **({"Range": f"bytes={got}-"} if got else {})}), timeout=60) as r:
        if r.status != 206:
            got = 0
        size, last = got + int(r.headers["Content-Length"]), -1
        note = DIR / "size"
        if got and (not note.exists() or note.read_text() != str(size)):   # inzwischen gibt es ein anderes Abbild
            part.unlink()
            raise RuntimeError("Der Download beginnt neu")
        note.write_text(str(size))
        with open(part, "ab" if got else "wb") as fh:
            while b := r.read(4 << 20):
                fh.write(b)
                got += len(b)
                if (p := got * 100 // size) != last:
                    last = p
                    state(state="load", pct=min(p, 99))
    if got != size:
        raise RuntimeError("Der Download ist unvollständig")
    part.replace(ISO)
    return True


# So heißen in Windows schon Gruppen und Konten. Ein Konto mit diesem Namen lässt die Einrichtung ganz am Ende scheitern
TAKEN = {"benutzer", "users", "user", "administrator", "administratoren", "administrators", "admin", "gast", "gäste", "guest", "guests", "system", "netzwerk", "network", "dienst", "service", "lokaler dienst", "defaultaccount",
         "hauptbenutzer", "gerätebesitzer", "jeder", "everyone", "con", "prn", "aux", "nul", "none", "kein", "windows"}


def account(name):
    n = re.sub(r'["/\\\[\]:;|=,+*?<>@%&\x00-\x1f]', "", name or "").strip(" .")[:20].strip(" .")
    return n if n and n.lower() not in TAKEN else "Mein PC"


def owner(cfg):
    """Name für das Konto in Windows: der volle Name am Laptop, sonst der Anmeldename."""
    if cfg.get("name"):
        return cfg["name"]
    for u in cfg.get("users") or [getpass.getuser()]:
        try:
            p = pwd.getpwnam(u)
            return p.pw_gecos.split(",")[0].strip() or p.pw_name
        except KeyError:
            continue
    return ""


def answers(name):
    """Antworten für die Windows-Einrichtung. Lizenzschlüssel, Ausgabe und Lizenzbedingungen fehlen mit Absicht: Danach fragt Windows
    am Anfang selbst, und nur der Benutzer kann das bestätigen. Der Rest läuft von allein, Datenabfragen werden abgelehnt."""
    name = escape(account(name))
    comp = lambda n, x: f'<component name="Microsoft-Windows-{n}" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">{x}</component>'  # noqa: E731
    lang = "<InputLocale>0407:00000407</InputLocale><SystemLocale>de-DE</SystemLocale><UILanguage>de-DE</UILanguage><UserLocale>de-DE</UserLocale>"
    part = lambda i, t, x: f'<CreatePartition wcm:action="add"><Order>{i}</Order><Type>{t}</Type>{x}</CreatePartition>'  # noqa: E731
    disk = ('<DiskConfiguration><Disk wcm:action="add"><DiskID>0</DiskID><WillWipeDisk>true</WillWipeDisk><CreatePartitions>'
            + part(1, "EFI", "<Size>300</Size>") + part(2, "MSR", "<Size>16</Size>") + part(3, "Primary", "<Extend>true</Extend>")
            + '</CreatePartitions><ModifyPartitions><ModifyPartition wcm:action="add"><Order>1</Order><PartitionID>1</PartitionID><Format>FAT32</Format></ModifyPartition>'
              '<ModifyPartition wcm:action="add"><Order>2</Order><PartitionID>3</PartitionID><Format>NTFS</Format><Letter>C</Letter></ModifyPartition></ModifyPartitions></Disk></DiskConfiguration>'
              '<ImageInstall><OSImage><InstallTo><DiskID>0</DiskID><PartitionID>3</PartitionID></InstallTo></OSImage></ImageInstall>')
    user = (f'<UserAccounts><LocalAccounts><LocalAccount wcm:action="add"><Name>{name}</Name><DisplayName>{name}</DisplayName><Group>Administrators</Group>'
            '<Password><Value></Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts></UserAccounts>'
            f'<AutoLogon><Enabled>true</Enabled><LogonCount>1</LogonCount><Username>{name}</Username><Password><Value></Value><PlainText>true</PlainText></Password></AutoLogon>'
            '<OOBE><HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE><ProtectYourPC>3</ProtectYourPC></OOBE><TimeZone>W. Europe Standard Time</TimeZone>')
    return ('<?xml version="1.0" encoding="utf-8"?>\n<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">'
            '<settings pass="windowsPE">' + comp("International-Core-WinPE", "<SetupUILanguage><UILanguage>de-DE</UILanguage></SetupUILanguage>" + lang) + comp("Setup", disk)
            + '</settings><settings pass="oobeSystem">' + comp("International-Core", lang) + comp("Shell-Setup", user) + "</settings></unattend>\n")


def helper(name):
    """Kleine CD mit den Antworten. Ohne sie fragt Windows wie gewohnt alles einzeln."""
    d, iso = DIR / "antworten", DIR / "antworten.iso"
    try:
        d.mkdir(exist_ok=True)
        (d / "autounattend.xml").write_text(answers(name))
        subprocess.run(["xorriso", "-as", "mkisofs", "-quiet", "-J", "-r", "-V", "ANTWORTEN", "-o", str(iso), str(d)], check=True, capture_output=True)
        return iso
    except (OSError, subprocess.SubprocessError) as e:
        print(f"Antworten: {e}", file=sys.stderr)
        return None


def domain(ram, cores, iso, disk, extra=None):
    """Gewöhnliche PC-Hardware (SATA, Intel-Netzwerk), damit Windows ohne zusätzliche Treiber läuft. TPM und Secure Boot, wie Windows 11 es verlangt."""
    return f"""<domain type='kvm'><name>{VM}</name><title>Windows 11</title>
<memory unit='GiB'>{ram}</memory><vcpu>{cores}</vcpu>
<os firmware='efi'><type arch='x86_64' machine='q35'>hvm</type><firmware><feature enabled='yes' name='secure-boot'/><feature enabled='yes' name='enrolled-keys'/></firmware></os>
<features><acpi/><apic/><smm state='on'/><hyperv mode='custom'><relaxed state='on'/><vapic state='on'/><spinlocks state='on' retries='8191'/><vpindex state='on'/><synic state='on'/><stimer state='on'/></hyperv></features>
<cpu mode='host-passthrough'><topology sockets='1' cores='{cores}' threads='1'/></cpu>
<clock offset='localtime'><timer name='rtc' tickpolicy='catchup'/><timer name='pit' tickpolicy='delay'/><timer name='hpet' present='no'/><timer name='hypervclock' present='yes'/></clock>
<pm><suspend-to-mem enabled='no'/><suspend-to-disk enabled='no'/></pm>
<devices>
<disk type='file' device='disk'><driver name='qemu' type='qcow2' cache='none' io='native' discard='unmap' detect_zeroes='unmap'/><source file='{escape(str(disk))}'/><target dev='sda' bus='sata' rotation_rate='1'/><boot order='1'/></disk>
<disk type='file' device='cdrom'><source file='{escape(str(iso))}'/><target dev='sdb' bus='sata'/><readonly/><boot order='2'/></disk>{f"<disk type='file' device='cdrom'><source file='{escape(str(extra))}'/><target dev='sdc' bus='sata'/><readonly/></disk>" if extra else ""}
<interface type='network'><source network='default'/><model type='e1000e'/></interface>
<tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>
<graphics type='spice' autoport='yes'><listen type='address' address='127.0.0.1'/><clipboard copypaste='yes'/></graphics>
<video><model type='qxl' vgamem='65536'/></video><sound model='ich9'/><audio id='1' type='spice'/>
<channel type='spicevmc'><target type='virtio' name='com.redhat.spice.0'/></channel>
<redirdev bus='usb' type='spicevmc'/><redirdev bus='usb' type='spicevmc'/><input type='tablet' bus='usb'/>
</devices></domain>"""


def install(show=True):
    cfg = json.loads(Path("/etc/raidpool-os/config.json").read_text())
    c = cfg["windows"]
    if virsh("domstate", VM, ok=False):
        return start() if show else None
    lock = open(DIR / "lock", "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:   # lädt oder installiert schon
        return None
    if not ISO.exists():
        state(state="load", pct=0)
        if not fetch(not show):
            return None
    with open(ISO, "rb") as fh:
        fh.seek(32769)
        if fh.read(5) != b"CD001":
            ISO.unlink()
            raise RuntimeError("Das Windows-Abbild ist beschädigt. Bitte noch einmal laden")
    disk = DIR / "windows.qcow2"
    if not disk.exists():
        subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disk), f"{int(c['disk'])}G"], check=True)
    virsh("net-autostart", "default", ok=False)
    f = DIR / "domain.xml"
    f.write_text(domain(int(c["ram"]), max(2, (os.cpu_count() or 4) // 2), ISO, disk, helper(owner(cfg))))
    virsh("define", str(f))
    STATE.unlink(missing_ok=True)
    if show:
        return start()
    virsh("net-start", "default", ok=False)
    virsh("start", VM)
    press()


def empty():
    """Ist auf der Platte noch kein Windows?"""
    try:
        return (DIR / "windows.qcow2").stat().st_blocks * 512 < 1e9
    except OSError:
        return False


def loaded(vm=VM, cd="sdb"):
    """So viele Bytes hat die Maschine seit dem Einschalten vom Abbild gelesen."""
    m = re.search(r"rd_bytes (\d+)", virsh("domblkstat", vm, cd, ok=False))
    return int(m[1]) if m else 0


def press(rounds=3, wait=60, vm=VM, cd="sdb"):
    """Windows fragt am Anfang nur wenige Sekunden lang nach einer Taste („Press any key to boot from CD“). Deshalb so lange drücken,
    bis es wirklich vom Abbild lädt, und sonst noch einmal von vorn beginnen."""
    for i in range(rounds):
        if i:
            virsh("reset", vm, ok=False)
        base, end = loaded(vm, cd), time.monotonic() + wait
        while time.monotonic() < end:
            if loaded(vm, cd) - base > BOOT:
                return True
            virsh("send-key", vm, "KEY_SPACE", ok=False)
            time.sleep(0.4)
    return False


def auto():
    """Beim ersten Start des fertigen Laptops. Klappt etwas nicht, versucht es der Dienst später erneut."""
    for f in DIR.iterdir():   # aus dem Setup, gehört noch root allein
        shutil.chown(f, group="libvirt")
        f.chmod(f.stat().st_mode | 0o060)
    install(show=False)
    if not virsh("domstate", VM, ok=False):
        raise RuntimeError("Windows ist noch nicht geladen")
    (DIR / "auto").unlink(missing_ok=True)


def start():
    virsh("net-start", "default", ok=False)
    STATE.unlink(missing_ok=True)
    s, new = virsh("domstate", VM), empty()
    if s == "paused":
        virsh("resume", VM)
    elif s != "running":   # ohne Windows darauf auch die Firmware frisch anlegen, damit sie die aktuellen Zertifikate kennt
        virsh("start", VM, *(["--reset-nvram"] if new else []))
    elif new and loaded() < BOOT:   # hängt seit dem letzten Mal am Startbild
        virsh("reset", VM)
    else:
        new = False
    launch("virt-viewer", "-c", URI, "--attach", "--full-screen", "--auto-resize=always", VM)
    if new and not press():
        raise RuntimeError("Windows startet nicht vom Abbild. Bitte die Datei neu laden")


def main():
    do = sys.argv[1] if len(sys.argv) > 1 else "status"
    if do == "status":
        print(json.dumps(status(), ensure_ascii=False))
    elif do == "load":
        DIR.mkdir(parents=True, exist_ok=True)
        ISO.exists() or fetch(True) or sys.exit(1)
    elif do in ("install", "start", "auto"):
        try:
            {"install": install, "start": start, "auto": auto}[do]()
        except Exception as e:
            state(state="none", note=str(e)[:160])
            raise
    elif do == "neu":   # im Terminal: Windows verwerfen und von vorn einrichten, das Abbild bleibt
        if input("Windows 11 und alles darin wird gelöscht und neu eingerichtet. Zum Fortfahren „ja“ eingeben: ").strip().lower() != "ja":
            sys.exit("Abgebrochen, es ist nichts passiert")
        if virsh("domstate", VM, ok=False) not in ("", "shut off"):
            virsh("destroy", VM)
        if virsh("domstate", VM, ok=False):
            virsh("undefine", VM, "--nvram", "--tpm")
        for f in ("windows.qcow2", "antworten.iso", "domain.xml", "state.json"):
            (DIR / f).unlink(missing_ok=True)
        print("Windows wird neu eingerichtet, das Fenster öffnet sich gleich …")
        install()
    elif do == "stop":
        virsh("shutdown", VM)
    else:
        sys.exit("status, install, start, stop oder neu")


if __name__ == "__main__":
    main()
