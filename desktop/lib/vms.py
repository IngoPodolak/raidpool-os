#!/usr/bin/env python3
"""Maschinen auf diesem Gerät (KVM über libvirt): ansehen, anlegen, ändern, kopieren, Sicherungspunkte, USB.
„open NAME“ startet eine Maschine und öffnet ihr Fenster. Alles andere ruft die Startseite über osserver.py auf."""
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path
from xml.sax.saxutils import escape

import windows
from start import start as launch

URI, DIR = windows.URI, windows.DIR   # auf dem Laptop ein eigenes Teilvolumen, „Zurück zum vorigen Stand“ lässt die Maschinen in Ruhe
GB, SYS, NET = 1 << 30, Path("/sys/bus/usb/devices"), Path("/sys/class/net")
TYPE = os.environ.get("RPOS_VIRT", "kvm")
KINDS = {"win11": "Windows 11", "win10": "Windows 10", "linux": "Linux", "other": "Anderes System"}
DISKS = (".qcow2", ".img", ".raw", ".vmdk", ".vdi", ".vhdx", ".vhd")
JOBS, LAST, LOCK = {}, {}, threading.Lock()
META = "https://github.com/IngoPodolak/raidpool-os"
SAYS = [(r"Cannot access storage file", "Eine Datei dieser Maschine fehlt"), (r"Cannot allocate memory|cannot set up guest memory", "Dafür ist gerade zu wenig Arbeitsspeicher frei"),
        (r"already in use|Failed to get .*lock", "Die Datei wird gerade von einer anderen Maschine benutzt"), (r"No space left", "Die Festplatte ist voll"),
        (r"/dev/kvm|KVM kernel|invalid argument.*virt type|does not support virt type", "Die Virtualisierung ist im BIOS des Geräts ausgeschaltet"),
        (r"Failed to connect socket|error: failed to connect|authentication unavailable|Permission denied", "Die Technik für Maschinen antwortet nicht. Bitte einmal ab- und wieder anmelden")]


def say(t):
    return next((v for k, v in SAYS if re.search(k, t, re.I)), "Das hat nicht geklappt: " + re.sub(r"^error:\s*", "", t.strip().split("\n")[-1])[:200])


def virsh(*a, ok=True, stdin=None):
    r = subprocess.run(["virsh", "-c", URI, *a], capture_output=True, text=True, input=stdin, env={**os.environ, "LC_ALL": "C.UTF-8"})
    if r.returncode and ok:
        raise ValueError(say(r.stderr))
    return "" if r.returncode else r.stdout.strip()


def ready():
    return bool(shutil.which("virsh") and shutil.which("qemu-img"))


def store(sub):
    d = DIR / sub
    d.mkdir(parents=True, exist_ok=True)
    return d


def downloads():
    r = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() if shutil.which("xdg-user-dir") else ""
    return Path(r) if r and Path(r) != Path.home() else Path.home() / "Downloads"   # ohne eigenen Ordner nennt das Programm den Benutzerordner


# ---------------------------------------------------------------- Ansehen
def names():
    return [x for x in virsh("list", "--all", "--name").split("\n") if x]


def check(n):
    if n not in names():
        raise ValueError("Diese Maschine gibt es nicht mehr")
    return n


def xml(n, live=False):
    return ET.fromstring(virsh("dumpxml", n, *([] if live else ["--inactive"])))


def stats():
    out, cur = {}, None
    for line in virsh("domstats", "--state", "--cpu-total", "--balloon", "--block", "--vcpu").split("\n"):
        line = line.strip()
        if m := re.match(r"Domain: '(.+)'$", line):
            cur = out.setdefault(m[1], {})
        elif cur is not None and "=" in line:
            k, v = line.split("=", 1)
            cur[k] = v
    return out


STATE = {"1": "running", "2": "running", "3": "paused", "4": "stopping", "7": "paused"}


def kind(x):
    k = x.find(f"metadata/{{{META}}}vm")
    if k is not None and k.get("kind") in KINDS:
        return k.get("kind")
    t = f"{x.findtext('name')} {x.findtext('title') or ''}".lower()
    return "win11" if "windows" in t or "win11" in t else "linux" if re.search("linux|ubuntu|debian|zorin|fedora|mint|arch", t) else "other"


def label(x):
    return x.findtext("title") or x.findtext("name")


def hardware(x):
    """Was erst nach dem nächsten Einschalten gilt, wenn man es im Betrieb ändert."""
    def src(i):
        s = i.find("source")
        return (i.get("type"), s is not None and (s.get("network") or s.get("dev") or s.get("bridge")))
    return (x.findtext("vcpu"), x.findtext("memory"), [src(i) for i in x.findall("devices/interface")],
            sorted(d.find("source").get("file") for d in x.findall("devices/disk") if d.get("device") == "disk" and d.find("source") is not None and d.find("source").get("file")))


def info(f):
    r = subprocess.run(["qemu-img", "info", "-U", "--output=json", str(f)], capture_output=True, text=True)
    return json.loads(r.stdout) if not r.returncode else {}


def disks(x):
    l = []
    for d in x.findall("devices/disk"):
        s = d.find("source")
        f = s.get("file") if s is not None else None
        l.append({"dev": d.find("target").get("dev"), "cd": d.get("device") == "cdrom", "file": f, "bus": d.find("target").get("bus")})
    return l


def usb():
    """USB-Geräte, die gerade am Laptop stecken. Verteiler zählen nicht."""
    l, read = [], lambda p: p.read_text(errors="replace").strip() if p.exists() else ""
    for d in sorted(SYS.glob("*")):
        v, p = read(d / "idVendor"), read(d / "idProduct")
        if not v or read(d / "bDeviceClass") == "09" or v == "1d6b":
            continue
        cls = {read(i / "bInterfaceClass") for i in d.glob("*:*")}
        l.append({"id": f"{v}:{p}", "n": " ".join(dict.fromkeys(f"{read(d / 'manufacturer')} {read(d / 'product')}".split())) or f"Gerät {v}:{p}",
                  "k": "keyboard" if "03" in cls else "usb-flash-drive" if "08" in cls else "webcam" if "0e" in cls else "bluetooth" if "e0" in cls else "headphones" if "01" in cls else "printer" if "07" in cls else "usb"})
    return list({x["id"]: x for x in l}.values())


def wired():
    """Netzwerkkabel für „eigene Adresse im Heimnetz“. Über WLAN geht das technisch nicht."""
    for i in sorted(NET.glob("*")):
        if (i / "device").exists() and not (i / "wireless").exists() and (i / "carrier").exists():
            try:
                if (i / "carrier").read_text().strip() == "1":
                    return i.name
            except OSError:   # ausgeschaltet
                continue
    return ""


def isos():
    l = [(f, "store") for f in [*store("abbilder").glob("*"), DIR / "Windows11.iso"] if f.exists()] + [(f, "downloads") for f in downloads().glob("*")]
    return sorted(({"id": f"{w}/{f.name}", "n": f.name, "size": f.stat().st_size, "at": int(f.stat().st_mtime), "k": "iso" if f.suffix.lower() == ".iso" else "disk", "w": w}
                   for f, w in l if f.is_file() and (f.suffix.lower() == ".iso" or f.suffix.lower() in DISKS)), key=lambda x: (x["w"] != "store", x["n"].lower()))


def image(i):
    """Aus der Kennung wieder den Pfad machen, nur für Dateien aus der eigenen Liste."""
    x = next((x for x in isos() if x["id"] == i), None)
    if not x:
        raise ValueError("Dieses Abbild gibt es nicht mehr")
    return (downloads() if x["w"] == "downloads" else DIR if i == "store/Windows11.iso" else store("abbilder")) / x["n"]


def memo(i):
    return store("vms") / f"{i}.json"


def points(i):
    try:
        return json.loads(memo(i).read_text())["points"]
    except (OSError, ValueError, KeyError):
        return []


def host():
    mem = {k: int(v) * 1024 for k, v in re.findall(r"(\w+):\s+(\d+) kB", Path("/proc/meminfo").read_text())}
    d = shutil.disk_usage(DIR if DIR.exists() else "/")
    return {"cores": os.cpu_count() or 1, "ram": mem["MemTotal"], "free": mem["MemAvailable"], "disk": d.free, "total": d.total, "kvm": Path("/dev/kvm").exists() or TYPE != "kvm", "lan": wired()}


def row(n, s):
    x = xml(n)
    st, i, now = STATE.get(s.get("state.state"), "off"), x.findtext("uuid"), time.monotonic()
    cpu, t = 0, int(s.get("cpu.time", 0))
    if st == "running":
        if n in LAST and now > LAST[n][1]:
            cpu = max(0, min(100, (t - LAST[n][0]) / 1e7 / (now - LAST[n][1]) / int(x.findtext("vcpu"))))
        if n not in LAST or now - LAST[n][1] > 1.5:
            LAST[n] = (t, now)
    else:
        LAST.pop(n, None)
    m, size = x.find("memory"), {"KiB": 1024, "MiB": 1 << 20, "GiB": GB, "bytes": 1}
    return {"id": n, "n": label(x), "kind": kind(x), "state": st, "cores": int(x.findtext("vcpu")), "ram": int(m.text) * size[m.get("unit", "KiB")],
            "cpu": round(cpu, 1), "mem": int(s.get("balloon.rss", 0)) * 1024, "disk": sum(int(v) for k, v in s.items() if re.match(r"block\.\d+\.capacity$", k)),
            "used": sum(Path(d["file"]).stat().st_blocks * 512 for d in disks(x) if not d["cd"] and d["file"] and Path(d["file"]).exists()),
            "points": len(points(i)), "job": next(({"t": j["t"], "pct": j["pct"]} for j in JOBS.values() if j.get("vm") == n and j["state"] == "run"), None)}


def overview():
    if not ready():
        return {"ready": False, "host": host(), "vms": [], "jobs": []}
    s = stats()
    now = time.time()
    for k in [k for k, j in JOBS.items() if j["state"] != "run" and now - j["end"] > 20]:
        del JOBS[k]
    return {"ready": True, "host": host(), "vms": sorted((row(n, v) for n, v in s.items()), key=lambda v: (v["state"] == "off", v["n"].lower())), "jobs": [{"id": k, **j} for k, j in JOBS.items()]}


def detail(n):
    x, s = xml(check(n)), stats().get(n, {})
    r, i = row(n, s), x.findtext("uuid")
    nic = x.find("devices/interface")
    src = nic.find("source") if nic is not None else None
    net = "off" if nic is None or (nic.find("link") is not None and nic.find("link").get("state") == "down") else "lan" if nic.get("type") in ("direct", "bridge") else "nat"
    mine = {f"{h.find('source/vendor').get('id')[2:]}:{h.find('source/product').get('id')[2:]}" for h in x.findall("devices/hostdev") if h.find("source/vendor") is not None}
    here = usb()
    ip = re.search(r"(\d+\.\d+\.\d+\.\d+)/", virsh("domifaddr", n, ok=False)) if r["state"] == "running" else None
    dl = []
    for d in disks(x):
        q = info(d["file"]) if d["file"] and not d["cd"] else {}
        dl.append({**{k: d[k] for k in ("dev", "cd")}, "n": Path(d["file"]).name if d["file"] else "", "size": q.get("virtual-size", 0), "used": q.get("actual-size", 0), "own": bool(d["file"] and str(DIR) in d["file"])})
    return {**r, "disks": dl, "net": net, "mac": nic.find("mac").get("address") if nic is not None else "", "ip": ip[1] if ip else "", "usb": [{**u, "on": u["id"] in mine} for u in here] + [{"id": u, "n": "Gerade nicht angesteckt", "k": "usb", "on": True} for u in mine - {u["id"] for u in here}],
            "auto": "enable" in re.search(r"Autostart:\s*(\w+)", virsh("dominfo", n) + "\nAutostart: x")[1], "points": points(i), "tpm": x.find("devices/tpm") is not None,
            "secure": any(f.get("name") == "secure-boot" and f.get("enabled") == "yes" for f in x.findall("os/firmware/feature")),
            "wait": r["state"] != "off" and hardware(x) != hardware(xml(n, True)), "note": src is not None and src.get("dev") or ""}


def picture(n):
    """Kleines Bild vom Bildschirm der laufenden Maschine."""
    f = Path(os.environ.get("XDG_RUNTIME_DIR") or "/tmp") / f"raidpool-vm-{os.getpid()}-{threading.get_ident()}"
    try:
        virsh("screenshot", check(n), str(f))
        from gi.repository import GdkPixbuf
        p = GdkPixbuf.Pixbuf.new_from_file(str(f))
        k = min(1, 960 / p.get_width())
        p = p.scale_simple(max(1, round(p.get_width() * k)), max(1, round(p.get_height() * k)), GdkPixbuf.InterpType.BILINEAR)
        return p.save_to_bufferv("jpeg", ["quality"], ["80"])[1]
    finally:
        f.unlink(missing_ok=True)


# ---------------------------------------------------------------- Aufgaben im Hintergrund
def job(t, f, vm=None):
    k = uuid.uuid4().hex[:8]
    JOBS[k] = {"t": t, "pct": 0, "state": "run", "vm": vm, "end": 0}

    def go():
        try:
            f(lambda p: JOBS[k].update(pct=max(0, min(99, int(p)))))
            JOBS[k].update(state="done", pct=100, end=time.time())
        except Exception as e:
            JOBS[k].update(state="bad", err=str(e)[:240], end=time.time())
    threading.Thread(target=go, daemon=True).start()
    return {"job": k}


def busy(n):
    if any(j.get("vm") == n and j["state"] == "run" for j in JOBS.values()):
        raise ValueError("Mit dieser Maschine läuft gerade noch eine Aufgabe")


def copy(a, b, tick, base=0, part=100):
    """Auf Btrfs sofort fertig, sonst mit Fortschritt."""
    tmp, size = b.with_name(b.name + ".neu"), max(1, a.stat().st_blocks * 512)
    p = subprocess.Popen(["cp", "--reflink=auto", "--sparse=always", str(a), str(tmp)], stderr=subprocess.PIPE, text=True)
    try:
        while p.poll() is None:
            if tmp.exists():
                tick(base + tmp.stat().st_blocks * 512 / size * part)
            time.sleep(0.3)
        if p.returncode:
            raise ValueError(say(p.stderr.read()))
        tmp.replace(b)
    finally:
        tmp.unlink(missing_ok=True)


def convert(a, b, tick):
    """Fremde Plattenabbilder (VMware, VirtualBox, Hyper-V, roh) in das eigene Format bringen."""
    tmp = b.with_name(b.name + ".neu")
    p = subprocess.Popen(["qemu-img", "convert", "-p", "-O", "qcow2", str(a), str(tmp)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try:
        t = ""
        while c := p.stdout.read(16):
            t = (t + c)[-60:]
            if m := re.findall(r"\((\d+)\.\d+/100%\)", t):
                tick(int(m[-1]))
        if p.wait():
            raise ValueError(say(p.stderr.read()))
        tmp.replace(b)
    finally:
        tmp.unlink(missing_ok=True)


# ---------------------------------------------------------------- Anlegen
def title(t):
    t = re.sub(r"[\x00-\x1f<>&\"'/\\]", "", str(t)).strip()[:40]
    if not t:
        raise ValueError("Bitte einen Namen eingeben")
    return t


def fresh(t):
    base = "vm-" + (re.sub(r"[^a-z0-9]+", "-", t.lower().translate(str.maketrans({"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss"}))).strip("-")[:30] or "maschine")
    have = set(names())
    return next(n for n in [base, *(f"{base}-{i}" for i in range(2, 999))] if n not in have and not (DIR / "vms" / n).exists())


def number(v, lo, hi, what):
    v = int(v)
    if not lo <= v <= hi:
        raise ValueError(f"{what}: möglich sind {lo} bis {hi}")
    return v


def nic(net, win, mac=""):
    m = f"<mac address='{mac}'/>" if mac else ""
    model = f"<model type='{'e1000e' if win else 'virtio'}'/>"
    if net == "lan":
        if not (dev := wired()):
            raise ValueError("Eine eigene Adresse im Heimnetz geht nur mit Netzwerkkabel")
        return f"<interface type='direct'>{m}<source dev='{dev}' mode='bridge'/>{model}</interface>"
    return f"<interface type='network'>{m}<source network='default'/>{model}{'<link state=' + chr(39) + 'down' + chr(39) + '/>' if net == 'off' else ''}</interface>"


def build(n, t, k, cores, ram, disk, iso, net):
    win = k.startswith("win")
    boot = "<firmware><feature enabled='yes' name='secure-boot'/><feature enabled='yes' name='enrolled-keys'/></firmware>" if win else "<firmware><feature enabled='no' name='secure-boot'/></firmware>"
    hv = "<hyperv mode='custom'><relaxed state='on'/><vapic state='on'/><spinlocks state='on' retries='8191'/><vpindex state='on'/><synic state='on'/><stimer state='on'/></hyperv>" if win and TYPE == "kvm" else ""
    bus, dev = ("sata", "sd") if win else ("virtio", "vd")
    return f"""<domain type='{TYPE}'><name>{n}</name><title>{escape(t)}</title><metadata><rp:vm xmlns:rp='{META}' kind='{k}'/></metadata>
<memory unit='GiB'>{ram}</memory><vcpu>{cores}</vcpu>
<os firmware='efi'><type arch='x86_64' machine='q35'>hvm</type>{boot}</os>
<features><acpi/><apic/>{"<smm state='on'/>" if win else ""}{hv}</features>
<cpu mode='{"host-passthrough" if TYPE == "kvm" else "maximum"}'><topology sockets='1' cores='{cores}' threads='1'/></cpu>
<clock offset='{"localtime" if win else "utc"}'><timer name='rtc' tickpolicy='catchup'/><timer name='pit' tickpolicy='delay'/><timer name='hpet' present='no'/>{"<timer name='hypervclock' present='yes'/>" if win and TYPE == "kvm" else ""}</clock>
<pm><suspend-to-mem enabled='no'/><suspend-to-disk enabled='no'/></pm>
<devices>
<disk type='file' device='disk'><driver name='qemu' type='qcow2' discard='unmap'/><source file='{escape(str(disk))}'/><target dev='{dev}a' bus='{bus}'/><boot order='1'/></disk>
<disk type='file' device='cdrom'>{f"<source file='{escape(str(iso))}'/>" if iso else ""}<target dev='sdz' bus='sata'/><readonly/><boot order='2'/></disk>
<controller type='usb' model='qemu-xhci'/>{nic(net, win)}
{"<tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>" if k == "win11" else ""}
<graphics type='spice' autoport='yes'><listen type='address' address='127.0.0.1'/><clipboard copypaste='yes'/></graphics>
<video><model type='{"qxl' vgamem='65536" if win else "virtio"}'/></video><sound model='ich9'/><audio id='1' type='spice'/>
<channel type='spicevmc'><target type='virtio' name='com.redhat.spice.0'/></channel><channel type='unix'><target type='virtio' name='org.qemu.guest_agent.0'/></channel>
<redirdev bus='usb' type='spicevmc'/><redirdev bus='usb' type='spicevmc'/><input type='tablet' bus='usb'/>{"" if win else "<rng model='virtio'><backend model='random'>/dev/urandom</backend></rng>"}
</devices></domain>"""


def create(d):
    h, t, k = host(), title(d["n"]), d["kind"]
    if k not in KINDS:
        raise ValueError("Unbekanntes System")
    if not h["kvm"]:
        raise ValueError("Die Virtualisierung ist im BIOS des Geräts ausgeschaltet")
    cores, ram = number(d["cores"], 1, h["cores"], "Prozessorkerne"), number(d["ram"], 1, max(1, h["ram"] // GB), "Arbeitsspeicher")
    src = image(d["src"]) if d.get("src") else None
    ready_made = src is not None and src.suffix.lower() != ".iso"
    size = 0 if ready_made else number(d["disk"], 8, 4000, "Festplatte")
    net = d.get("net") if d.get("net") in ("nat", "lan", "off") else "nat"
    nic(net, True)   # vorher prüfen, nicht erst nach dem Kopieren
    with LOCK:
        n = fresh(t)
        folder = store("vms") / n
        folder.mkdir()

    def go(tick):
        try:
            disk, iso = folder / "platte.qcow2", None
            if ready_made:
                convert(src, disk, tick)
            else:
                subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(disk), f"{size}G"], check=True, capture_output=True)
                if src:   # aus Downloads kommt es in die Sammlung, dort darf die Maschine lesen
                    iso = src if DIR in src.parents else store("abbilder") / src.name
                    if not iso.exists():
                        copy(src, iso, tick)
            f = folder / "neu.xml"
            f.write_text(build(n, t, k, cores, ram, disk, iso, net))
            virsh("define", str(f))
            f.unlink()
        except Exception:
            shutil.rmtree(folder, ignore_errors=True)
            raise
        if d.get("start"):
            launch(sys.executable, str(Path(__file__).resolve()), "open", n)
    return {**job(f"{t} wird angelegt", go), "id": n}


# ---------------------------------------------------------------- Ändern
def define(x):
    f = store("vms") / f".{uuid.uuid4().hex}.xml"
    try:
        f.write_text(ET.tostring(x, encoding="unicode"))
        virsh("define", str(f))
    finally:
        f.unlink(missing_ok=True)


def state_of(n):
    return "off" if virsh("domstate", n) in ("shut off", "crashed") else "on"


def change(n, d):
    """Name, Kerne, Arbeitsspeicher, Netzwerk. Gilt bei laufender Maschine ab dem nächsten Einschalten."""
    x, h = xml(check(n)), host()
    if "n" in d:
        t = x.find("title")
        if t is None:
            t = ET.SubElement(x, "title")
        t.text = title(d["n"])
    if "cores" in d:
        c = str(number(d["cores"], 1, h["cores"], "Prozessorkerne"))
        x.find("vcpu").text = c
        x.find("vcpu").attrib.pop("current", None)
        if (cpu := x.find("cpu")) is not None:
            for old in cpu.findall("topology"):
                cpu.remove(old)
            ET.SubElement(cpu, "topology", sockets="1", cores=c, threads="1")
    if "ram" in d:
        r = number(d["ram"], 1, max(1, h["ram"] // GB), "Arbeitsspeicher")
        for k in ("memory", "currentMemory"):
            if (m := x.find(k)) is not None:
                m.text, m.attrib = str(r), {"unit": "GiB"}
    if "net" in d:
        if d["net"] not in ("nat", "lan", "off"):
            raise ValueError("Unbekanntes Netzwerk")
        dev, old = x.find("devices"), x.find("devices/interface")
        mac = old.find("mac").get("address") if old is not None and old.find("mac") is not None else ""
        new = ET.fromstring(nic(d["net"], kind(x).startswith("win"), mac))
        if old is not None:
            if old.find("model") is not None:
                new.find("model").set("type", old.find("model").get("type"))
            dev.insert(list(dev).index(old), new)
            dev.remove(old)
        else:
            dev.append(new)
    define(x)
    if "net" in d and state_of(n) == "on":   # Kabel ziehen und stecken geht sofort
        if m := re.search(r"([0-9a-f]{2}(:[0-9a-f]{2}){5})", virsh("domiflist", n, ok=False)):
            virsh("domif-setlink", n, m[1], "down" if d["net"] == "off" else "up", ok=False)


def grow(n, dev, size):
    x = xml(check(n))
    busy(n)
    d = next((d for d in disks(x) if d["dev"] == dev and not d["cd"]), None)
    if not d:
        raise ValueError("Diese Festplatte gibt es nicht")
    have = info(d["file"]).get("virtual-size", 0)
    size = number(size, 1, 4000, "Festplatte")
    if size * GB <= have:
        raise ValueError("Eine Festplatte lässt sich nur vergrößern")
    if state_of(n) == "on":
        virsh("blockresize", n, dev, f"{size}GiB")
    else:
        r = subprocess.run(["qemu-img", "resize", "-f", "qcow2", d["file"], f"{size}G"], capture_output=True, text=True)
        if r.returncode:
            raise ValueError(say(r.stderr))


def more(n, size):
    """Zweite Festplatte."""
    x = xml(check(n))
    size, have = number(size, 1, 4000, "Festplatte"), {d["dev"] for d in disks(x)}
    bus = next((d["bus"] for d in disks(x) if not d["cd"]), "virtio")
    dev = next(p for p in (("sd" if bus == "sata" else "vd") + c for c in "bcdefghij") if p not in have)
    f = store("vms") / n
    f.mkdir(exist_ok=True)
    f = f / f"platte-{uuid.uuid4().hex[:6]}.qcow2"
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", str(f), f"{size}G"], check=True, capture_output=True)
    e = ET.fromstring(f"<disk type='file' device='disk'><driver name='qemu' type='qcow2' discard='unmap'/><source file='{escape(str(f))}'/><target dev='{dev}' bus='{bus}'/></disk>")
    try:
        x.find("devices").append(e)
        define(x)
    except ValueError:
        f.unlink()
        raise


def less(n, dev):
    """Zusätzliche Festplatte samt Inhalt löschen. Die erste bleibt, sie gehört zum System."""
    x = xml(check(n))
    l = [d for d in x.findall("devices/disk") if d.get("device") == "disk"]
    e = next((d for d in l if d.find("target").get("dev") == dev), None)
    if e is None or e is l[0]:
        raise ValueError("Die Systemplatte lässt sich nicht entfernen")
    if state_of(n) == "on":
        raise ValueError("Dafür muss die Maschine ausgeschaltet sein")
    f = Path(e.find("source").get("file"))
    x.find("devices").remove(e)
    define(x)
    if DIR in f.parents:
        f.unlink(missing_ok=True)


def disc(n, src):
    """Abbild ins CD-Laufwerk legen oder herausnehmen, auch im Betrieb."""
    x, on = xml(check(n)), state_of(n) == "on"
    cd = next((d["dev"] for d in disks(x) if d["cd"]), None)
    f = None
    if src:
        f = image(src)
        if f.suffix.lower() != ".iso":
            raise ValueError("Ins Laufwerk passt nur eine ISO-Datei")
    if not cd:
        if on:
            raise ValueError("Dafür muss die Maschine ausgeschaltet sein")
        x.find("devices").append(ET.fromstring("<disk type='file' device='cdrom'><target dev='sdz' bus='sata'/><readonly/></disk>"))
        define(x)
        cd = "sdz"

    def go(tick):
        g = f
        if f and DIR not in f.parents:
            g = store("abbilder") / f.name
            if not g.exists():
                copy(f, g, tick)
        virsh("change-media", n, cd, *([str(g), "--update"] if g else ["--eject"]), "--config", *(["--live"] if on else []), "--force")
    return job("Abbild wird eingelegt", go, n) if f and DIR not in f.parents else go(lambda p: None)


def plug(n, i, on):
    if not re.fullmatch(r"[0-9a-f]{4}:[0-9a-f]{4}", i):
        raise ValueError("Unbekanntes Gerät")
    v, p = i.split(":")
    if on and i not in {u["id"] for u in usb()}:
        raise ValueError("Dieses Gerät ist nicht mehr angesteckt")
    if on and (other := next((label(xml(o)) for o in names() if o != n and state_of(o) == "on" and f"id='0x{v}'/>\n        <product id='0x{p}'" in virsh("dumpxml", o)), None)):
        raise ValueError(f"Das Gerät gehört gerade zu {other}")
    f = store("vms") / f".{uuid.uuid4().hex}.xml"
    try:
        f.write_text(f"<hostdev mode='subsystem' type='usb'><source startupPolicy='optional'><vendor id='0x{v}'/><product id='0x{p}'/></source></hostdev>")
        do = "attach-device" if on else "detach-device"
        if state_of(check(n)) == "on":
            virsh(do, n, str(f), "--live", ok=on)
        virsh(do, n, str(f), "--config")
    finally:
        f.unlink(missing_ok=True)


def power(n, do):
    check(n)
    if do in ("start", "view"):
        busy(n)
        return launch(sys.executable, str(Path(__file__).resolve()), "open", n)
    if do == "resume":
        return virsh("resume", n)
    a = {"stop": "shutdown", "off": "destroy", "restart": "reboot", "pause": "suspend"}.get(do)
    if not a:
        raise ValueError("Unbekannter Befehl")
    virsh(a, n)


# ---------------------------------------------------------------- Sicherungspunkte: im Plattenabbild selbst, brauchen nur Platz für das, was sich danach ändert
def images(x):
    return [d["file"] for d in disks(x) if not d["cd"] and d["file"] and d["file"].endswith(".qcow2")]


def snap(flag, tag, f):
    r = subprocess.run(["qemu-img", "snapshot", flag, tag, f], capture_output=True, text=True)
    if r.returncode:
        raise ValueError(say(r.stderr))


def keep(i, l):
    f = memo(i).with_suffix(".neu")
    f.write_text(json.dumps({"points": l}, ensure_ascii=False))
    f.replace(memo(i))


def rest(n, tick, end=180):
    """Herunterfahren und warten, bis die Maschine wirklich aus ist."""
    if state_of(n) == "off":
        return False
    t0 = time.monotonic()
    while state_of(n) == "on":
        gone = time.monotonic() - t0
        if gone > end:
            raise ValueError("Die Maschine fährt nicht herunter. Bitte darin selbst ausschalten und noch einmal versuchen")
        if int(gone) % 20 == 0:   # manche Systeme überhören die erste Bitte
            virsh("shutdown", n, ok=False)
        tick(gone / end * 80)
        time.sleep(1)
    return True


def point(n, t):
    x, t = xml(check(n)), title(t)
    busy(n)
    i, tag = x.findtext("uuid"), time.strftime("rp%Y%m%d%H%M%S")

    def go(tick):
        was, done = rest(n, tick), []
        try:
            for f in images(x):
                snap("-c", tag, f)
                done.append(f)
        except ValueError:
            for f in done:
                snap("-d", tag, f)
            raise
        keep(i, [*points(i), {"id": tag, "n": t, "at": int(time.time()), "cores": int(x.findtext("vcpu"))}])
        if was:
            launch(sys.executable, str(Path(__file__).resolve()), "open", n)
    return job(f"„{t}“ wird gesichert", go, n)


def back(n, tag):
    x = xml(check(n))
    busy(n)
    i = x.findtext("uuid")
    if tag not in {p["id"] for p in points(i)}:
        raise ValueError("Diesen Sicherungspunkt gibt es nicht mehr")
    if state_of(n) == "on":
        raise ValueError("Dafür muss die Maschine ausgeschaltet sein")
    l = [f for f in images(x) if any(s["name"] == tag for s in info(f).get("snapshots", []))]
    if not l:
        raise ValueError("Der Sicherungspunkt ist nicht mehr lesbar")

    def go(tick):
        for f in l:
            snap("-a", tag, f)
    return job("Zurück zum Sicherungspunkt", go, n)


def forget(n, tag):
    x = xml(check(n))
    busy(n)
    i = x.findtext("uuid")
    if state_of(n) == "on":
        raise ValueError("Dafür muss die Maschine ausgeschaltet sein")

    def go(tick):
        for f in images(x):
            if any(s["name"] == tag for s in info(f).get("snapshots", [])):
                snap("-d", tag, f)
        keep(i, [p for p in points(i) if p["id"] != tag])
    return job("Sicherungspunkt wird gelöscht", go, n)


# ---------------------------------------------------------------- Kopieren und löschen
def clone(n, t):
    x, t = xml(check(n)), title(t)
    busy(n)
    if state_of(n) == "on":
        raise ValueError("Zum Kopieren muss die Maschine ausgeschaltet sein")
    with LOCK:
        new = fresh(t)
        folder = store("vms") / new
        folder.mkdir()

    def go(tick):
        try:
            l = [d for d in x.findall("devices/disk") if d.get("device") == "disk" and d.find("source") is not None]
            for k, d in enumerate(l):
                f = folder / ("platte.qcow2" if not k else f"platte-{k + 1}.qcow2")
                copy(Path(d.find("source").get("file")), f, tick, k * 100 / len(l), 100 / len(l))
                for s in info(f).get("snapshots", []):
                    snap("-d", s["name"], str(f))
                d.find("source").set("file", str(f))
            x.find("name").text = new
            if x.find("title") is None:
                ET.SubElement(x, "title")
            x.find("title").text = t
            x.remove(x.find("uuid"))
            o = x.find("os")
            for k in ("nvram", "loader"):   # die Kopie bekommt ihre eigene Firmware
                for e in o.findall(k):
                    o.remove(e)
            for e in x.findall("devices/interface/mac"):
                next(p for p in x.findall("devices/interface") if e in list(p)).remove(e)
            for e in x.findall("devices/hostdev"):
                x.find("devices").remove(e)
            define(x)
        except Exception:
            shutil.rmtree(folder, ignore_errors=True)
            raise
    return {**job(f"{t} wird kopiert", go, n), "id": new}


def delete(n):
    x = xml(check(n))
    busy(n)
    if state_of(n) == "on":
        raise ValueError("Bitte zuerst ausschalten")
    files = [Path(d["file"]) for d in disks(x) if not d["cd"] and d["file"]]
    virsh("undefine", n, "--nvram", "--tpm")
    for f in files:
        if DIR in f.parents:
            f.unlink(missing_ok=True)
    memo(x.findtext("uuid")).unlink(missing_ok=True)
    if n == windows.VM:
        for f in ("antworten.iso", "domain.xml", "state.json"):
            (DIR / f).unlink(missing_ok=True)
    elif (DIR / "vms" / n).is_dir():
        shutil.rmtree(DIR / "vms" / n, ignore_errors=True)


def drop(i):
    """Ein Abbild aus der Sammlung löschen. Was in Downloads liegt, gehört dem Dateimanager."""
    f = image(i)
    if DIR not in f.parents:
        raise ValueError("Dateien aus Downloads löschst du im Dateimanager")
    for n in names():
        if any(d["file"] == str(f) for d in disks(xml(n))):
            raise ValueError(f"Das Abbild liegt noch im Laufwerk von {label(xml(n))}")
    f.unlink()


def auto(n, on):
    virsh("autostart", check(n), *([] if on else ["--disable"]))


def do(d):
    """Ein Auftrag der Startseite."""
    n, w = str(d.get("id") or ""), d["do"]
    f = {"create": lambda: create(d), "power": lambda: power(n, d["v"]), "set": lambda: change(n, {k: d[k] for k in ("n", "cores", "ram", "net") if k in d}), "grow": lambda: grow(n, d["dev"], d["size"]),
         "more": lambda: more(n, d["size"]), "less": lambda: less(n, d["dev"]), "disc": lambda: disc(n, d.get("src")), "usb": lambda: plug(n, str(d["usb"]), bool(d["on"])), "auto": lambda: auto(n, bool(d["on"])),
         "point": lambda: point(n, d["n"]), "back": lambda: back(n, d["tag"]), "forget": lambda: forget(n, d["tag"]), "clone": lambda: clone(n, d["n"]), "delete": lambda: delete(n), "drop": lambda: drop(str(d["src"]))}.get(w)
    if not f:
        raise ValueError("Unbekannter Befehl")
    return f() or {"ok": True}


def opens(n):
    """Starten und das Fenster zeigen. Windows von einer CD braucht am Anfang einen Tastendruck."""
    x = xml(check(n))
    if n == windows.VM:
        return windows.start()
    virsh("net-start", "default", ok=False)
    s, cd = virsh("domstate", n), next((d for d in disks(x) if d["cd"] and d["file"]), None)
    first = next((d["file"] for d in disks(x) if not d["cd"]), None)
    press = s == "shut off" and kind(x).startswith("win") and cd and first and Path(first).stat().st_blocks * 512 < 1e9
    if s == "paused":
        virsh("resume", n)
    elif s != "running":
        virsh("start", n)
    launch("virt-viewer", "-c", URI, "--attach", "--auto-resize=always", n)
    if press:
        windows.press(vm=n, cd=cd["dev"])


if __name__ == "__main__":
    if sys.argv[1:2] == ["open"] and len(sys.argv) == 3:
        opens(sys.argv[2])
    else:
        print(json.dumps(overview(), ensure_ascii=False, indent=1))
