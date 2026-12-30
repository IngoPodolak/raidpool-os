"""Rechner: Datenträger, Arbeitsspeicher, Netzwerk. Dazu der Läufer für Befehle."""
import asyncio
import json
import os
import re

OSES = {"ntfs": "Windows", "BitLocker": "Windows (BitLocker)", "ext4": "Linux", "btrfs": "Linux", "crypto_LUKS": "Linux (verschlüsselt)", "LVM2_member": "Linux", "apfs": "macOS"}


class Failed(Exception):
    pass


class Runner:
    """Führt Befehle aus. Im Probelauf schreibt er sie nur mit, verändert wird dann nichts."""

    def __init__(self, dry=False, log=None):
        self.dry, self.log, self.calls = dry, log or (lambda t: None), []

    async def __call__(self, *cmd, data=None, ok=(0,), env=None, line=None):
        cmd = [str(c) for c in cmd]
        self.calls.append(cmd)
        self.log("$ " + " ".join(cmd))
        if self.dry:
            return ""
        p = await asyncio.create_subprocess_exec(*cmd, stdin=asyncio.subprocess.PIPE if data is not None else asyncio.subprocess.DEVNULL,
                                                 stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT, env={**os.environ, "LC_ALL": "C.UTF-8", **(env or {})})
        if data is not None:
            p.stdin.write(data.encode())
            p.stdin.close()
        out, rest = [], ""
        while chunk := await p.stdout.read(4096):
            parts = re.split(r"[\r\n]", rest + chunk.decode(errors="replace"))
            rest = parts.pop()
            for x in filter(None, parts):
                out.append(x)
                line(x) if line else self.log(x)
        out.append(rest)
        if await p.wait() not in ok:
            raise Failed(f"{cmd[0]}: " + " ".join("\n".join(out[-6:]).split())[-400:])
        return "\n".join(out)

    def write(self, path, content, mode=0o644):
        self.calls.append(["write", path])
        if self.dry:
            return
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
        with os.fdopen(fd, "w") as fh:
            fh.write(content)
        os.chmod(path, mode)


def parse_disks(raw, live=()):
    """Nur Datenträger, auf die installiert werden darf: beschreibbar, eingelegt und nicht der Setup-Stick selbst."""
    out = []
    for d in json.loads(raw)["blockdevices"]:
        parts = d.get("children") or []
        mounts = [m for x in [d, *parts] for m in (x.get("mountpoints") or []) if m]
        if d.get("type") != "disk" or d.get("ro") or not d.get("size") or re.match(r"/dev/(zram|loop|sr|fd|nbd)", d["path"]):
            continue
        if d["path"] in live or any(m == "/" or m.startswith("/run/live") for m in mounts):
            continue
        found = sorted({OSES[x["fstype"]] for x in [d, *parts] if x.get("fstype") in OSES})
        out.append({"path": d["path"], "name": " ".join((d.get("model") or "Datenträger").split()), "size": int(d["size"]), "usb": d.get("tran") == "usb",
                    "ssd": not d.get("rota"), "found": found, "serial": (d.get("serial") or "")[-4:]})
    return out


async def disks(run):
    raw = await run("lsblk", "-J", "-b", "-o", "PATH,TYPE,SIZE,MODEL,SERIAL,TRAN,ROTA,RO,FSTYPE,MOUNTPOINTS")
    return parse_disks(raw or '{"blockdevices":[]}')


def ram_gb():
    with open("/proc/meminfo") as fh:
        return round(int(fh.readline().split()[1]) / 1048576)


def secure_boot():
    try:
        with open("/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c", "rb") as fh:
            return fh.read()[4] == 1
    except OSError:
        return False


def facts():
    cpu = open("/proc/cpuinfo").read()
    return {"ram": ram_gb(), "uefi": os.path.isdir("/sys/firmware/efi"), "secure": secure_boot(), "virt": bool(re.search(r"\b(vmx|svm)\b", cpu)),
            "battery": any(n.startswith("BAT") for n in os.listdir("/sys/class/power_supply")) if os.path.isdir("/sys/class/power_supply") else False}


def nm(line):
    """Zeile von „nmcli -t“ zerlegen, Doppelpunkte im Namen sind maskiert."""
    return [x.replace("\\:", ":").replace("\\\\", "\\") for x in re.split(r"(?<!\\):", line)]


async def wifi(run):
    best = {}
    for row in (await run("nmcli", "-t", "-f", "SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes", ok=(0, 1, 8, 10))).splitlines():
        f = nm(row)
        if len(f) == 3 and f[0] and f[1].isdigit() and int(f[1]) > best.get(f[0], {}).get("p", -1):
            best[f[0]] = {"n": f[0], "p": int(f[1]), "lock": bool(f[2])}
    return sorted(best.values(), key=lambda x: -x["p"])[:20]


async def join(run, name, password):
    # Passwort über eine Datei nur für root, damit es in keiner Prozessliste steht
    path = "/run/raidpool-setup/wifi"
    run.write(path, f"802-11-wireless-security.psk:{password}\n", 0o600)
    try:
        await run("nmcli", "connection", "delete", "raidpool-wlan", ok=(0, 10))
        sec = ["wifi-sec.key-mgmt", "wpa-psk"] if password else []
        await run("nmcli", "connection", "add", "type", "wifi", "con-name", "raidpool-wlan", "ssid", name, *sec)
        await run("nmcli", "--wait", "30", "connection", "up", "raidpool-wlan", "passwd-file", path)
    finally:
        if os.path.exists(path):
            os.unlink(path)
