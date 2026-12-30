#!/usr/bin/env python3
"""Echter Durchlauf in einer virtuellen Maschine: Stick starten, Laptop installieren, vom Datenträger starten.
Aufruf: vm.py <stick.iso> <Ordner> [--install]. Braucht KVM und OVMF."""
import base64, http.cookiejar, json, re, shutil, socket, subprocess, sys, time, urllib.error, urllib.request  # noqa: E401
from pathlib import Path

ISO, OUT, FULL, SERVER, WLAN = sys.argv[1], Path(sys.argv[2]), "--install" in sys.argv, "--server" in sys.argv, "--wlan" in sys.argv
OUT.mkdir(parents=True, exist_ok=True)
CODE, VARS = "/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"
shutil.copy(VARS, OUT / "vars.fd")
DISK = OUT / "disk.qcow2"
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", DISK, "120G"], check=True)
web = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))


def cred(name, text):
    return ["-smbios", "type=11,value=io.systemd.credential.binary:" + name + "=" + base64.b64encode(text.encode()).decode()]


# Nur im Test: Protokoll des laufenden Systems auf die serielle Schnittstelle
DEBUG = [*cred("systemd.extra-unit.pruefung.service", "[Unit]\nDefaultDependencies=no\nAfter=systemd-journald.service\n[Service]\nExecStart=/bin/sh -c 'exec journalctl -b -f -n all --no-hostname > /dev/ttyS0'\n"),
         *cred("systemd.unit-dropin.sysinit.target", "[Unit]\nWants=pruefung.service\n")]


HERE = Path(__file__).parent
NAME = "disk"
if WLAN:   # Prüfskript nur im Test ins laufende System geben
    DEBUG += cred("tmpfiles.extra", "f~ /run/pruefung.sh 0755 - - - " + base64.b64encode((HERE / "im_stick.sh").read_bytes()).decode() + "\n")
    DEBUG += cred("systemd.extra-unit.wlan-pruefung.service", "[Unit]\nBefore=NetworkManager.service\nAfter=systemd-tmpfiles-setup.service\n[Service]\nExecStart=/bin/bash /run/pruefung.sh\n")
    DEBUG += cred("systemd.unit-dropin.multi-user.target", "[Unit]\nWants=wlan-pruefung.service\n")


def follow(log, kabel=None, limit=2400):
    """Liest die Meldungen aus dem System mit, macht auf Zuruf Bilder und gibt zurück, was fehlschlug."""
    t0, at, bad, heard = time.time(), 0, [], False
    while time.time() - t0 < limit:
        time.sleep(1)
        if not heard and time.time() - t0 > 900:   # Start hängt
            break
        lines = (OUT / log).read_text(errors="replace").splitlines()
        for x in lines[at:-1]:
            if "@@ " in x:
                x, heard = x.split("@@ ", 1)[1].strip(), True
                print("  ", x[:600], flush=True)
                with open(OUT / "ergebnis.txt", "a") as fh:
                    print(log, x[:600], file=fh)
                if x.startswith("bild "):
                    shot(x[5:])
                if x.startswith("FEHL"):
                    bad.append(x)
                if x == "kabel":
                    mon("set_link n on")
                if x == "neustart":   # das System startet jetzt in den früheren Stand
                    time.sleep(25)
                    login("zurueck")
                if x == "ende":
                    return bad
        at = max(at, len(lines) - 1)
    return [*bad, "Zeit abgelaufen"]


def keys(t):
    for c in t:
        mon("sendkey " + {"-": "slash", "z": "y", "y": "z"}.get(c, c))   # deutsche Tastatur
    mon("sendkey ret")


def login(name):
    time.sleep(40)
    if CRYPT:
        shot(f"1-entsperren-{name}")
        keys("pruefung-zy1")
    time.sleep(100)
    shot(f"2-anmeldung-{name}")
    mon("sendkey ret")
    time.sleep(5)
    keys("pruefung-zy1")


def vm(stick):
    s = OUT / "mon.sock"
    s.unlink(missing_ok=True)
    return subprocess.Popen(["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "3", "-m", "9G", "-machine", "q35", "-drive", f"if=pflash,format=raw,readonly=on,file={CODE}", "-drive", f"if=pflash,format=raw,file={OUT}/vars.fd",
                             "-drive", f"file={DISK},if=none,id=d,discard=unmap", "-device", "nvme,drive=d,serial=TEST1", *(["-drive", f"file={ISO},media=cdrom,readonly=on"] if stick else []),
                             "-netdev", "user,id=n,hostfwd=tcp:127.0.0.1:8080-:80", "-device", "virtio-net-pci,netdev=n", "-device", "virtio-vga", "-display", "none", *DEBUG, "-monitor", f"unix:{s},server,nowait",
                             "-serial", f"file:{OUT}/serial-{'stick' if stick else NAME}.log"])


def mon(cmd):
    with socket.socket(socket.AF_UNIX) as c:
        c.connect(str(OUT / "mon.sock"))
        time.sleep(.3)
        c.sendall(cmd.encode() + b"\n")
        time.sleep(1.5)


def shot(name):
    mon(f"screendump {OUT}/{name}.ppm")


def api(path, data=None):
    q = urllib.request.Request("http://127.0.0.1:8080/api/" + path, json.dumps(data).encode() if data is not None else None, {"X-Setup": "1", "Content-Type": "application/json"})
    try:
        with web.open(q, timeout=8 if data == {} else 60) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        sys.exit(f"{path}: {e.code} {e.read().decode()[:400]}")


def root(c, o=None):
    subprocess.run(["sudo", "bash", "-c", c], stdout=o and open(OUT / o, "w"), stderr=subprocess.STDOUT, check=not o)


CRYPT = "--crypt" in sys.argv
OPEN = f"modprobe nbd max_part=8; qemu-nbd -c /dev/nbd0 {DISK}; sleep 3; R=/dev/nbd0p3; {CRYPT and "echo -n pruefung-zy1 | cryptsetup open --key-file - $R rptest; R=/dev/mapper/rptest" or ":"}; mkdir -p /mnt/i; mount -o subvol=@ $R /mnt/i; mount -o subvol=@log $R /mnt/i/var/log"
CLOSE = "umount -R /mnt/i; [ -e /dev/mapper/rptest ] && cryptsetup close rptest; qemu-nbd -d /dev/nbd0; sleep 2"


def prepare():
    """Prüfskript auf die installierte Platte legen. Es gehört nicht zum Produkt."""
    root(f"""{OPEN}; install -m 755 {HERE}/im_laptop.sh /mnt/i/usr/local/bin/pruefung
printf '[Unit]\\nAfter=graphical.target\\n[Service]\\nExecStart=/usr/local/bin/pruefung\\nTimeoutStartSec=infinity\\n[Install]\\nWantedBy=graphical.target\\n' > /mnt/i/etc/systemd/system/pruefung.service
mkdir -p /mnt/i/etc/systemd/system/graphical.target.wants; ln -sf ../pruefung.service /mnt/i/etc/systemd/system/graphical.target.wants/; {CLOSE}""")


def look():
    """Protokoll des installierten Systems direkt von seiner Platte lesen."""
    root(OPEN)
    root("journalctl -D /mnt/i/var/log/journal --no-pager -b -2 -o short | tail -n 6000", "journal-disk.txt")
    root("journalctl -D /mnt/i/var/log/journal --no-pager -b -1 -o short | tail -n 3000", "journal-zurueck.txt")
    root("journalctl -D /mnt/i/var/log/journal --no-pager -b -0 -o short | tail -n 3000", "journal-offline.txt")
    root(CLOSE)


p = vm(True)
if WLAN:
    try:
        time.sleep(2)
        mon("set_link n off")
        r = follow("serial-stick.log", limit=900)
        shot("wlan-ende")
        for f in OUT.glob("*.ppm"):
            subprocess.run(["convert", f, f.with_suffix(".png")], check=False)
            f.unlink()
        sys.exit("\n".join(r) if r else 0)
    finally:
        p.kill()
        DISK.unlink(missing_ok=True)
try:
    t0, n = time.time(), 0
    while time.time() - t0 < 300:
        time.sleep(3)
        if time.time() - t0 > 30 * (n + 1):
            n += 1
            shot(f"0-start-{n:02}")
        try:
            api("hello", {})
            break
        except (OSError, ValueError):
            continue
    else:
        shot("kein-start")
        sys.exit("Das Setup antwortet nicht")
    h = api("hello", {"claim": True})
    print("Setup läuft:", h["version"], h["facts"], flush=True)
    time.sleep(25)
    shot("1-setup")
    time.sleep(20)
    shot("1-setup-b")
    d = api("disks")
    print(d)
    assert [x["path"] for x in d] == ["/dev/nvme0n1"] and api("net")["online"]
    if FULL:
        api("start", {"mode": "desktop", "disk": d[0]["path"], "erase": d[0]["path"], "name": "Max Test", "user": "max", "password": "pruefung-zy1", "host": "testgeraet", "apps": ["vlc", "netflix", "avatar", "whatsapp"], "windows": {"disk": 64, "ram": 4}, "crypt": CRYPT})
        last = None
        for _ in range(900):
            time.sleep(6)
            s = api("progress")
            if (s["step"], s["pct"] // 5) != last:
                last = (s["step"], s["pct"] // 5)
                print(s["pct"], s["text"], s["note"], flush=True)
            if s["state"] != "run":
                break
        q = urllib.request.Request("http://127.0.0.1:8080/api/log", headers={"X-Setup": "1"})
        (OUT / "protokoll.txt").write_text(re.sub(r"\n{2,}", "\n", web.open(q).read().decode()))
        assert s["state"] == "done", s
        mon("quit")
        p.wait(30)
        prepare()
        bad = []
        for NAME, wired in (("disk", True), ("offline", False)):   # zweiter Start ganz ohne Netz
            p = vm(False)
            if not wired:
                time.sleep(2)
                mon("set_link n off")
            login(NAME)
            bad += follow(f"serial-{NAME}.log", limit=3000 if wired else 700)
            shot(f"8-ende-{NAME}")
            mon("system_powerdown")
            try:
                p.wait(90)
            except subprocess.TimeoutExpired:
                mon("quit")
                p.wait(20)
        look()
        assert not bad, bad
    if SERVER:
        api("start", {"mode": "server", "disk": d[0]["path"], "erase": d[0]["path"], "name": "Max Test", "user": "max", "password": "pruefung-zy1", "host": "testserver", "apps": ["music"], "remote": "none"})
        for _ in range(200):
            time.sleep(5)
            try:
                s = api("progress")
            except OSError:
                break
            print(s["pct"], s["text"], flush=True)
            if s["state"] != "run":
                break
        q = urllib.request.Request("http://127.0.0.1:8080/api/log", headers={"X-Setup": "1"})
        try:
            (OUT / "protokoll-server.txt").write_text(web.open(q, timeout=10).read().decode())
        except OSError:
            pass
        assert s["state"] != "error", s
        ok, t0, n = False, time.time(), 0
        while time.time() - t0 < 2400 and not ok:   # Proxmox installiert sich, startet neu und meldet sich auf Port 80
            time.sleep(20)
            if time.time() - t0 > 120 * n:
                n += 1
                shot(f"4-proxmox-{n:02}")
            try:
                with urllib.request.urlopen("http://127.0.0.1:8080/", timeout=8) as r:
                    t = r.read().decode()
                    ok = "Dein Server" in t
            except OSError:
                pass
        assert ok, "Der Server meldet sich nicht"
        print("Server meldet sich nach", round((time.time() - t0) / 60), "Minuten")
        for _ in range(30):
            time.sleep(30)
            with urllib.request.urlopen("http://127.0.0.1:8080/", timeout=20) as r:
                t = r.read().decode()
            (OUT / "server.html").write_text(t)
            if "Dein Server ist fertig" in t or ("class=bad" in t and "Cannot connect" not in t):
                break
        print(re.sub(r"<style>.*?</style>|<[^>]+>", " ", t, flags=re.S))
        shot("5-proxmox")
finally:
    if p.poll() is None:
        p.kill()
    for f in OUT.glob("*.ppm"):
        subprocess.run(["convert", f, f.with_suffix(".png")], check=False)
        f.unlink()
    DISK.unlink(missing_ok=True)
