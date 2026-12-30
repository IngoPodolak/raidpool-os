#!/usr/bin/env python3
"""Windows 11 als Maschine in RAIDPool OS (KVM, dieselbe Technik wie bei Proxmox). Befehle: status, install, start, stop."""
import json
import os
import re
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
DIR = Path("/var/lib/raidpool-os/windows")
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
        return {"state": "running" if s == "running" else "ready"}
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


def fetch():
    if f := own_iso():
        state(state="load", pct=99, note="Abbild aus Downloads wird übernommen")
        subprocess.run(["cp", "--reflink=auto", f, ISO], check=True)
        return True
    try:
        url = find_link()
    except Exception as e:
        print(e, file=sys.stderr)
        state(state="none", note="Bitte „Windows 11 (x64) Deutsch“ im Browser laden, danach hier noch einmal auf Installieren")
        launch("xdg-open", PAGE)
        return False
    part = ISO.with_suffix(".part")
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=60) as r, open(part, "wb") as fh:
        size, got, last = int(r.headers["Content-Length"]), 0, -1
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


def domain(ram, cores, iso, disk):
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
<disk type='file' device='cdrom'><source file='{escape(str(iso))}'/><target dev='sdb' bus='sata'/><readonly/><boot order='2'/></disk>
<interface type='network'><source network='default'/><model type='e1000e'/></interface>
<tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>
<graphics type='spice' autoport='yes'><listen type='address' address='127.0.0.1'/><clipboard copypaste='yes'/></graphics>
<video><model type='qxl' vgamem='65536'/></video><sound model='ich9'/><audio id='1' type='spice'/>
<channel type='spicevmc'><target type='virtio' name='com.redhat.spice.0'/></channel>
<redirdev bus='usb' type='spicevmc'/><redirdev bus='usb' type='spicevmc'/><input type='tablet' bus='usb'/>
</devices></domain>"""


def install():
    c = json.loads(Path("/etc/raidpool-os/config.json").read_text())["windows"]
    if virsh("domstate", VM, ok=False):
        return start()
    state(state="load", pct=0)
    if not ISO.exists() and not fetch():
        return None
    disk = DIR / "windows.qcow2"
    if not disk.exists():
        subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disk), f"{int(c['disk'])}G"], check=True)
    virsh("net-autostart", "default", ok=False)
    f = DIR / "domain.xml"
    f.write_text(domain(int(c["ram"]), max(2, (os.cpu_count() or 4) // 2), ISO, disk))
    virsh("define", str(f))
    STATE.unlink(missing_ok=True)
    return start()


def start():
    virsh("net-start", "default", ok=False)
    if virsh("domstate", VM) != "running":
        virsh("start", VM)
    launch("virt-viewer", "-c", URI, "--attach", "--full-screen", "--auto-resize=always", VM)


def main():
    do = sys.argv[1] if len(sys.argv) > 1 else "status"
    if do == "status":
        print(json.dumps(status(), ensure_ascii=False))
    elif do in ("install", "start"):
        try:
            {"install": install, "start": start}[do]()
        except Exception as e:
            state(state="none", note=str(e)[:160])
            raise
    elif do == "stop":
        virsh("shutdown", VM)
    else:
        sys.exit("status, install, start oder stop")


if __name__ == "__main__":
    main()
