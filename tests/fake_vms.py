# Nachgestellte Maschinen für Bilder und Klicktests
import io, time  # noqa: E401
from PIL import Image, ImageDraw, ImageFilter
GB, V = 1 << 30, o.vms  # noqa: F821
NOW = 1798713000
P = [{"id": "rp1", "n": "Frisch installiert", "at": NOW - 86400 * 2, "cores": 4}, {"id": "rp2", "n": "Mit allen Programmen", "at": NOW - 7200, "cores": 4}]
L = [{"id": "raidpool-windows", "n": "Windows 11", "kind": "win11", "state": "running", "cores": 6, "ram": 12 * GB, "cpu": 23.0, "mem": 7 * GB, "disk": 128 * GB, "used": 41 * GB, "points": P, "net": "nat", "ip": "192.168.122.41", "tpm": True, "secure": True, "auto": False},
     {"id": "vm-linux", "n": "Linux zum Testen", "kind": "linux", "state": "running", "cores": 2, "ram": 4 * GB, "cpu": 6.0, "mem": 2 * GB, "disk": 40 * GB, "used": 9 * GB, "points": P[:1], "net": "lan", "ip": "192.168.1.57", "tpm": False, "secure": False, "auto": True},
     {"id": "vm-alt", "n": "Alte Buchhaltung", "kind": "win10", "state": "off", "cores": 2, "ram": 4 * GB, "cpu": 0, "mem": 0, "disk": 64 * GB, "used": 22 * GB, "points": [], "net": "off", "ip": "", "tpm": False, "secure": True, "auto": False}]
I = [{"id": "store/Windows11.iso", "n": "Windows11.iso", "size": 7_800_000_000, "at": NOW - 9000, "k": "iso", "w": "store"}, {"id": "store/linux-desktop-24.04.iso", "n": "linux-desktop-24.04.iso", "size": 5_900_000_000, "at": NOW - 86400 * 3, "k": "iso", "w": "store"},
     {"id": "downloads/debian-13-netinst.iso", "n": "debian-13-netinst.iso", "size": 780_000_000, "at": NOW - 3600, "k": "iso", "w": "downloads"}, {"id": "downloads/Buchhaltung.vmdk", "n": "Buchhaltung.vmdk", "size": 21_000_000_000, "at": NOW - 86400 * 9, "k": "disk", "w": "downloads"}]
U = [{"id": "0781:5581", "n": "USB-Stick 64 GB", "k": "usb-flash-drive"}, {"id": "04a9:1912", "n": "Drucker", "k": "printer"}, {"id": "046d:085e", "n": "Webcam", "k": "webcam"}, {"id": "0bda:8771", "n": "Bluetooth-Adapter", "k": "bluetooth"}, {"id": "046a:0113", "n": "Tastatur", "k": "keyboard"}]
ON, JOBS = {"0781:5581"}, []


def overview():
    return {"ready": True, "host": {"cores": 16, "ram": 32 * GB, "free": 14 * GB, "disk": 412 * 10**9, "total": 10**12, "kvm": True, "lan": "eth0"}, "vms": [{**{k: v[k] for k in ("id", "n", "kind", "state", "cores", "ram", "cpu", "mem", "disk", "used")}, "points": len(v["points"]), "job": None} for v in L], "jobs": JOBS}


def detail(n):
    v = next(v for v in L if v["id"] == n)
    b = "sd" if v["kind"].startswith("win") else "vd"
    return {**v, "job": None, "mac": "52:54:00:12:34:56", "wait": v.get("wait", False), "note": "", "usb": [{**u, "on": u["id"] in ON} for u in U],
            "disks": [{"dev": b + "a", "cd": False, "n": "platte.qcow2", "size": v["disk"], "used": v["used"], "own": True}, *([{"dev": b + "b", "cd": False, "n": "platte-2.qcow2", "size": 64 * GB, "used": 18 * GB, "own": True}] if n == "raidpool-windows" else []), {"dev": "sdz", "cd": True, "n": v.get("iso", "Windows11.iso" if n == "raidpool-windows" else ""), "size": 0, "used": 0, "own": True}]}


def picture(n):
    win = "windows" in n
    im = Image.new("RGB", (960, 540), "#0b3d91" if win else "#3a1c4a")
    d = ImageDraw.Draw(im)
    for r in range(9):
        d.ellipse((300 - r * 40, 60 + r * 30, 900 - r * 20, 640 + r * 20), fill=(20 + r * 16, 90 + r * 14, 190 + r * 7) if win else (90 + r * 14, 40 + r * 10, 90 + r * 6))
    im = im.filter(ImageFilter.GaussianBlur(26))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 506, 960, 540), fill="#10141d")
    for k in range(6):
        d.rounded_rectangle((380 + k * 34, 512, 402 + k * 34, 534), 6, fill=("#5aa2ff", "#f0a63a", "#37c978", "#e5484d", "#a986ff", "#dfe4ee")[k])
    d.rounded_rectangle((150, 70, 640, 400), 12, fill="#f5f7fb")
    d.rounded_rectangle((150, 70, 640, 104), 12, fill="#dfe5f0")
    for k in range(9):
        d.rounded_rectangle((176, 130 + k * 28, 176 + (380 if k % 3 else 260), 142 + k * 28), 5, fill="#c3ccdb")
    b = io.BytesIO()
    im.save(b, "JPEG", quality=88)
    return b.getvalue()


def do(d):
    CALLS.append(["vms", {k: d[k] for k in d}])  # noqa: F821
    v, w = next((v for v in L if v["id"] == d.get("id")), None), d["do"]
    if w == "power":
        v["state"] = {"start": "running", "resume": "running", "view": v["state"], "restart": "running", "pause": "paused"}.get(d["v"], "off")
    elif w == "set":
        v.update({k: d[k] * GB if k == "ram" else d[k] for k in ("n", "cores", "ram", "net") if k in d}, wait=v["state"] != "off" and "n" not in d)
    elif w == "usb":
        (ON.add if d["on"] else ON.discard)(d["usb"])
    elif w == "auto":
        v["auto"] = d["on"]
    elif w == "point":
        v["points"] = [*v["points"], {"id": "rp" + str(int(time.time())), "n": d["n"], "at": int(time.time()), "cores": 2}]
    elif w == "forget":
        v["points"] = [p for p in v["points"] if p["id"] != d["tag"]]
    elif w == "disc":
        v["iso"] = d.get("src", "").split("/")[-1]
    elif w == "delete":
        L.remove(v)
    elif w in ("create", "clone"):
        L.append({**L[2], "id": "vm-neu", "n": d["n"], "kind": d.get("kind", "other"), "cores": d.get("cores", 2), "points": []})
    return {"ok": True}


V.overview, V.detail, V.isos, V.picture, V.do = overview, detail, lambda: I, picture, do
