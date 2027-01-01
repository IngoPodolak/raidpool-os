"""Unterseiten des Schnellmenüs: Bluetooth (nachgebildet), Ton (echter Tondienst) und IP-Einstellungen (echter NetworkManager mit einem Testanschluss).
Braucht root, systemd-udevd, pulseaudio, network-manager, bluez-Vorlage von python-dbusmock. Mit WLAN=1 stattdessen ein nachgebildetes WLAN.
Aufruf: CHECK=tests/schnell_check.py tests/fenster_check.sh <raidpool>"""
import os
from pathlib import Path

import dbus

exec(Path(__file__).with_name("echt_check.py").read_text().split("time.sleep(6)")[0])  # noqa: S102
T = Path(os.environ["XDG_RUNTIME_DIR"])
RUN = []


def go(*c, **k):
    RUN.append(subprocess.Popen(c, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, **k))


def sh(*c): return subprocess.run(c, capture_output=True, text=True).stdout.strip()  # noqa: E704


def js(x): return e("const S=L.sys,P=L._panel;" + x).replace(chr(92), "")  # noqa: E704


sysbus = dbus.bus.BusConnection(os.environ["DBUS_SYSTEM_BUS_ADDRESS"])
if os.environ.get("WLAN"):
    go("python3.12", "-m", "dbusmock", "--system", "--template", "networkmanager")
    time.sleep(2)
    nm = dbus.Interface(sysbus.get_object("org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager"), "org.freedesktop.DBus.Mock")
    w = nm.AddWiFiDevice("w0", "wlan0", dbus.UInt32(30))
    for i, (n, power, sec) in enumerate((("Zuhause", 82, 0x100), ("Gäste", 60, 0x100), ("Café offen", 35, 0), ("Büro", 48, 0x200))):
        ap = nm.AddAccessPoint(w, f"ap{i}", n, f"00:11:22:33:44:0{i}", dbus.UInt32(2), dbus.UInt32(5200), dbus.UInt32(300), dbus.Byte(power), dbus.UInt32(sec))
    nm.AddWiFiConnection(w, "c0", "Zuhause", "wpa-psk")
    time.sleep(2)
    x, y = map(float, js("const [x,y]=L._sBox.get_transformed_position(); `${x+60},${y+40}`").split(","))
    tap(x, y)
    time.sleep(1)
    js("P.go('_netz');1")
    time.sleep(1.2)
    print(js("JSON.stringify(S.lan.nets.map(n=>[n.name,n.power,n.lock,n.known,n.firm]))"))
    is_("WLAN-Netze stehen nach Stärke da", js("S.lan.nets.length") == "4")
    shot("s_wlan")
    js("P._join(S.lan.nets.find(n=>n.name==='Gäste'));1")
    time.sleep(.6)
    shot("s_passwort")
    is_("Gesichertes Netz fragt nach dem Passwort", js("!!P._form") == "true")
    for p in RUN:
        p.terminate()
    raise SystemExit(bool(BAD))

go("python3.12", "-m", "dbusmock", "--system", "--template", "bluez5")
conf = T / "nm.conf"
conf.write_text("[main]\nplugins=keyfile\nauth-polkit=false\ndhcp=internal\ndns=none\nrc-manager=unmanaged\n[keyfile]\n" + f"path={T}/nm\nunmanaged-devices=*,except:interface-name:dummy9\n[device]\nmatch-device=interface-name:dummy9\nmanaged=1\n")
(T / "nm").mkdir()
(T / "nm/test.nmconnection").write_text("[connection]\nid=Kabel Büro\nuuid=6a3f0c52-1f11-4d5b-9a55-0123456789ab\ntype=ethernet\ninterface-name=dummy9\n[ipv4]\nmethod=manual\naddress1=192.168.1.20/24,192.168.1.1\ndns=192.168.1.1;\n[ipv6]\nmethod=disabled\n")
os.chmod(T / "nm/test.nmconnection", 0o600)
subprocess.run("ip link show dummy9 >/dev/null 2>&1 || ip link add dummy9 type veth peer name dummy8; pgrep systemd-udevd || /lib/systemd/systemd-udevd --daemon; sleep 1; udevadm trigger -c add /sys/class/net/dummy9; udevadm settle -t 5", shell=True, stdout=subprocess.DEVNULL, check=False)
sh("ip", "link", "set", "dummy9", "up")
sh("ip", "link", "set", "dummy8", "up")
RUN.append(subprocess.Popen(["NetworkManager", "--no-daemon", f"--config={conf}", f"--state-file={T}/nm.state", f"--pid-file={T}/nm.pid", "--debug"], stdout=open("/tmp/nm.log", "w"), stderr=subprocess.STDOUT))
penv = {**os.environ, "HOME": str(Path.home())}
go("pulseaudio", "-n", "--exit-idle-time=-1", "--daemonize=no", "--disallow-exit", "-L", "module-native-protocol-unix", "-L", "module-null-sink sink_name=laut sink_properties=device.description=Lautsprecher", "-L", "module-null-sink sink_name=tv sink_properties=device.description=HDMI-Fernseher", env=penv)
time.sleep(3)
b = dbus.Interface(sysbus.get_object("org.bluez", "/"), "org.bluez.Mock")
b.AddAdapter("hci0", "laptop")
for a, n, icon in (("AA:BB:CC:00:00:01", "Kopfhörer Pro", "audio-headphones"), ("AA:BB:CC:00:00:02", "Maus", "input-mouse"), ("AA:BB:CC:00:00:03", "Tastatur neu", "input-keyboard")):
    b.AddDevice("hci0", a, n)
    d = sysbus.get_object("org.bluez", "/org/bluez/hci0/dev_" + a.replace(":", "_"))
    m = dbus.Interface(d, "org.freedesktop.DBus.Mock")
    m.UpdateProperties("org.bluez.Device1", {"Icon": icon})
for a in ("AA:BB:CC:00:00:01", "AA:BB:CC:00:00:02"):
    b.PairDevice("hci0", a)
b.ConnectDevice("hci0", "AA:BB:CC:00:00:02")
time.sleep(5)
js("S.bt=true;S._say();1")
x, y = map(float, js("const [x,y]=L._sBox.get_transformed_position(); `${x+60},${y+40}`").split(","))
tap(x, y)
time.sleep(1.2)
shot("s_start")
is_("Kabel steht mit Namen da", js("S.netName") == "Kabel Büro")
# ---------- Bluetooth
js("P.go('_blue');1")
time.sleep(1.2)
shot("s_blue")
mine = js("JSON.stringify(S.blue.mine.map(d=>[d.name,d.on,d.sign]))")
print(mine, js("JSON.stringify(S.blue.near.map(d=>d.name))"))
is_("Gekoppelte Geräte, verbundene zuerst", mine.startswith('[["Maus",true,"mouse"],["Kopfh'))
js("S.blue.click(S.blue.mine.find(d=>/Kopf/.test(d.name)).path);1")
is_("Verbinden klappt", soon(lambda: js("String(S.blue.mine.find(d=>/Kopf/.test(d.name)).on)") == "true"))
js("S.blue.click(S.blue.near[0].path);1")
is_("Neues Gerät wird gekoppelt", soon(lambda: js("String(S.blue.mine.length)") == "3"))
js("S.blue.forget(S.blue.mine.find(d=>d.name==='Maus').path);1")
is_("Entfernen klappt", soon(lambda: "Maus" not in js("JSON.stringify(S.blue.mine.map(d=>d.name))")))
js("S.blue.RequestConfirmationAsync(['/org/bluez/hci0/dev_AA_BB_CC_00_00_03',1234],{return_value(){global._ja=1},return_dbus_error(){global._ja=0}});1")
time.sleep(.8)
shot("s_code")
js("S.blue.answer(true);1")
is_("Code wird bestätigt", js("String(global._ja)") == "1")
# ---------- Ton
js("P.go('_ton');1")
time.sleep(1.2)
shot("s_ton")
outs = js("JSON.stringify(S.ton.outs.map(o=>[o.name,o.sign,o.on]))")
print(outs)
is_("Ausgänge stehen da", "Lautsprecher" in outs and "HDMI" in outs)
js("S.ton.use(S.ton.outs.find(o=>/HDMI/.test(o.name)).id);1")
is_("Ausgang wechseln", soon(lambda: sh("pactl", "get-default-sink") == "tv"))
n = sh("pactl", "load-module", "module-null-sink", "sink_name=ohr", "sink_properties=device.description=Kopfhörer")
is_("Kopfhörer werden von selbst benutzt", soon(lambda: sh("pactl", "get-default-sink") == "ohr"))
sh("pactl", "unload-module", n)
is_("danach wieder der vorige Ausgang", soon(lambda: sh("pactl", "get-default-sink") == "tv"))
js("S.ton.setAuto(false);1")
n = sh("pactl", "load-module", "module-null-sink", "sink_name=ohr", "sink_properties=device.description=Kopfhörer")
time.sleep(2)
is_("ausgeschaltet bleibt alles, wie es ist", sh("pactl", "get-default-sink") == "tv")
js("S.ton.setAuto(true);1")
# ---------- Netz
js("P.go('_netz');1")
time.sleep(1)
shot("s_netz")
js("P._port='dummy9';P.go('_ip');1")
time.sleep(1.2)
shot("s_ip")
adr = lambda: sh("ip", "-4", "-br", "addr", "show", "dummy9")  # noqa: E731
print(js("JSON.stringify(S.lan.setup('dummy9'))"), adr())
js("global._e='?';S.lan.apply('dummy9',{man:true,ip:'10.20.30.40',mask:'255.255.0.0',gate:'10.20.0.1',dns:'1.1.1.1, 9.9.9.9'},x=>global._e=x);1")
is_("Feste IP ist sofort aktiv", soon(lambda: "10.20.30.40/16" in adr()))
print(js("JSON.stringify([global._e,S.lan.setup('dummy9')])"))
js("S.lan.apply('dummy9',null,x=>global._e=x);1")
is_("Zurück auf automatisch", soon(lambda: "10.20.30.40" not in adr()))
is_("die festen Werte bleiben gemerkt", '"ip":"10.20.30.40"' in js("JSON.stringify(S.lan.setup('dummy9'))"))
js("P.go('_schirme');1")
time.sleep(1)
shot("s_schirme")
for p in reversed(RUN):
    p.terminate()
print("FEHLER:" if BAD else "alles ok", *BAD)
raise SystemExit(bool(BAD))
