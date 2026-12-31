"""Maschinen gegen echtes libvirt und QEMU (ohne KVM, also langsam). Braucht root, libvirtd, ovmf, swtpm."""
import os, subprocess, sys, tempfile, time  # noqa: E401
from pathlib import Path
T = Path(tempfile.mkdtemp(prefix="vms", dir="/var/lib")); T.chmod(0o755)  # noqa: E702
os.environ.update(RPOS_WINDOWS=str(T / "w"), RPOS_VIRT="qemu", HOME=str(T))
(T / "Downloads").mkdir()
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import vms  # noqa: E402
CALLS, bad = [], 0
vms.launch = lambda *a: CALLS.append(a)


def ok(t, v):
    global bad
    bad += not v
    print("ok  " if v else "FEHL", t, "" if v else v)


def wait(r):
    while (j := vms.JOBS[r["job"]])["state"] == "run":
        time.sleep(0.1)
    if j["state"] == "bad":
        print("     Aufgabe:", j["err"])
    return j["state"] == "done"


def no(t, f):
    try:
        f()
        ok(t, False)
    except ValueError as e:
        ok(f"{t}: {e}", True)


iso = T / "Downloads/Test Linux.iso"
with open(iso, "wb") as f:
    f.truncate(30 << 20); f.seek(32769); f.write(b"CD001")  # noqa: E702
subprocess.run(["qemu-img", "create", "-q", "-f", "vmdk", str(T / "Downloads/Fertig.vmdk"), "3G"], check=True)
for n in vms.names():
    if n.startswith("vm-"):
        vms.virsh("destroy", n, ok=False); vms.virsh("undefine", n, "--nvram", "--tpm", ok=False)  # noqa: E702
r = vms.do({"do": "create", "n": "Müllers Testrechner", "kind": "linux", "cores": 2, "ram": 1, "disk": 10, "src": "downloads/Test Linux.iso", "net": "nat", "start": True})
ok("Linux anlegen", wait(r) and r["id"] == "vm-muellers-testrechner" and CALLS[-1][-2:] == ("open", r["id"]))
a = r["id"]
r = vms.do({"do": "create", "n": "Windows Test", "kind": "win11", "cores": 2, "ram": 2, "disk": 64, "net": "nat"})
ok("Windows 11 mit TPM und Secure Boot anlegen", wait(r) and vms.detail(r["id"])["tpm"] and vms.detail(r["id"])["secure"]); w = r["id"]  # noqa: E702
r = vms.do({"do": "create", "n": "Fertig", "kind": "other", "cores": 1, "ram": 1, "src": "downloads/Fertig.vmdk"})
ok("Fertiges Abbild übernehmen", wait(r) and vms.detail(r["id"])["disks"][0]["size"] == 3 << 30); c = r["id"]  # noqa: E702
vms.opens(a); time.sleep(4)  # noqa: E702
v = next(x for x in vms.overview()["vms"] if x["id"] == a)
ok("Starten und Fenster öffnen", v["state"] == "running" and CALLS[-1][0] == "virt-viewer")
time.sleep(2); v = next(x for x in vms.overview()["vms"] if x["id"] == a); print("    ", v)  # noqa: E702
ok("Auslastung", v["cpu"] > 0 and v["mem"] > 1e7)
try:
    ok("Bild vom Bildschirm", vms.picture(a)[:2] == b"\xff\xd8")
except ImportError as e:
    print("     übersprungen:", e)
vms.do({"do": "set", "id": a, "cores": 1, "n": "Neuer Name"}); d = vms.detail(a)  # noqa: E702
ok("Im Betrieb geändert, gilt später", d["wait"] and d["cores"] == 1 and d["n"] == "Neuer Name")
vms.do({"do": "set", "id": a, "net": "off"}); ok("Netzwerk aus", vms.detail(a)["net"] == "off")  # noqa: E702
vms.do({"do": "grow", "id": a, "dev": "vda", "size": 12}); ok("Platte im Betrieb größer", vms.detail(a)["disks"][0]["size"] == 12 << 30)  # noqa: E702
vms.do({"do": "disc", "id": a}); ok("CD heraus", not vms.detail(a)["disks"][1]["n"])  # noqa: E702
vms.do({"do": "disc", "id": a, "src": "store/Test Linux.iso"}); ok("CD hinein", vms.detail(a)["disks"][1]["n"] == "Test Linux.iso")  # noqa: E702
no("Benutztes Abbild bleibt", lambda: vms.do({"do": "drop", "src": "store/Test Linux.iso"}))
no("Laufende Maschine nicht löschen", lambda: vms.do({"do": "delete", "id": a}))
no("Kleiner geht nicht", lambda: vms.do({"do": "grow", "id": a, "dev": "vda", "size": 5}))
no("Fremder Pfad", lambda: vms.do({"do": "disc", "id": a, "src": "store/../../../etc/passwd"}))
no("Fremde Maschine", lambda: vms.do({"do": "power", "id": "--all", "v": "off"}))
vms.do({"do": "power", "id": a, "v": "pause"}); ok("Pause", vms.detail(a)["state"] == "paused"); vms.do({"do": "power", "id": a, "v": "resume"})  # noqa: E702
vms.do({"do": "power", "id": a, "v": "off"}); time.sleep(1); ok("Aus", vms.detail(a)["state"] == "off")  # noqa: E702
vms.do({"do": "more", "id": a, "size": 5}); ok("Zweite Platte", len(vms.detail(a)["disks"]) == 3)  # noqa: E702
D = vms.images(vms.xml(a))[0]
io = lambda c: subprocess.run(["qemu-io", "-c", c, D], capture_output=True, text=True).stdout  # noqa: E731
io("write -P 0x11 0 64k")
ok("Sicherungspunkt", wait(vms.do({"do": "point", "id": a, "n": "Vor dem Update"}))); io("write -P 0x22 0 64k"); tag = vms.detail(a)["points"][0]["id"]  # noqa: E702
ok("Danach geändert", "failed" in io("read -P 0x11 0 64k")); ok("Zurück", wait(vms.do({"do": "back", "id": a, "tag": tag})) and "failed" not in io("read -P 0x11 0 64k"))  # noqa: E702
vms.do({"do": "grow", "id": a, "dev": "vda", "size": 14}); ok("Größer trotz Sicherungspunkt", vms.detail(a)["disks"][0]["size"] == 14 << 30)  # noqa: E702
r = vms.do({"do": "clone", "id": a, "n": "Kopie"}); ok("Kopieren", wait(r)); k, d = vms.detail(r["id"]), vms.detail(a)  # noqa: E702
ok("Kopie ist eigenständig", k["mac"] != d["mac"] and k["disks"][0]["size"] == d["disks"][0]["size"] and not k["points"] and len(k["disks"]) == 3)
vms.opens(r["id"]); time.sleep(2); ok("Kopie startet", vms.detail(r["id"])["state"] == "running"); vms.do({"do": "power", "id": r["id"], "v": "off"})  # noqa: E702
vms.opens(a); time.sleep(2); vms.rest = lambda n, tick: (vms.virsh("destroy", n), True)[1]  # noqa: E702
ok("Sichern im Betrieb: aus, sichern, wieder an", wait(vms.do({"do": "point", "id": a, "n": "Zweiter"})) and CALLS[-1][-2:] == ("open", a) and len(vms.detail(a)["points"]) == 2)
ok("Punkt löschen", wait(vms.do({"do": "forget", "id": a, "tag": tag})) and len(vms.detail(a)["points"]) == 1)
vms.do({"do": "less", "id": a, "dev": "vdb"}); ok("Zweite Platte weg", len(vms.detail(a)["disks"]) == 2)  # noqa: E702
vms.do({"do": "auto", "id": a, "on": True}); ok("Mit dem Laptop starten", vms.detail(a)["auto"]); vms.do({"do": "auto", "id": a, "on": False}); ok("Doch nicht", not vms.detail(a)["auto"])  # noqa: E702
S = T / "usb/1-4"; (S / "1-4:1.0").mkdir(parents=True)  # noqa: E702
for x, y in (("idVendor", "0781"), ("idProduct", "5581"), ("bDeviceClass", "00"), ("manufacturer", "Beispiel"), ("product", "USB-Stick"), ("1-4:1.0/bInterfaceClass", "08")):
    (S / x).write_text(y)
vms.SYS = T / "usb"
vms.do({"do": "usb", "id": a, "usb": "0781:5581", "on": True}); u = vms.detail(a)["usb"]; ok("USB zuweisen", u == [{"id": "0781:5581", "n": "Beispiel USB-Stick", "k": "usb-flash-drive", "on": True}])  # noqa: E702
vms.do({"do": "usb", "id": a, "usb": "0781:5581", "on": False}); ok("USB zurück", not vms.detail(a)["usb"][0]["on"])  # noqa: E702
if vms.shutil.which("swtpm_setup"):
    vms.virsh("start", w, ok=False); ok("Windows-Maschine startet mit TPM", vms.detail(w)["state"] == "running"); vms.virsh("destroy", w, ok=False)  # noqa: E702
for n in (a, w, c, r.get("id"), "vm-kopie"):
    if n in vms.names():
        vms.do({"do": "delete", "id": n})
ok("Alles gelöscht", not [n for n in vms.names() if n.startswith("vm-")] and not list((vms.DIR / "vms").iterdir()))
vms.do({"do": "drop", "src": "store/Test Linux.iso"}); ok("Abbild gelöscht, Download bleibt", iso.exists() and not (vms.DIR / "abbilder/Test Linux.iso").exists())  # noqa: E702
vms.shutil.rmtree(T)
sys.exit(bad)
