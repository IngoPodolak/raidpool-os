import os
import asyncio, base64, gzip, importlib.util, json, re, subprocess, sys, tomllib, types  # noqa: E401
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "setup"))
from raidpool_setup import desktop, proxmox, system  # noqa: E402
from raidpool_setup.plan import Bad, check  # noqa: E402

CAT = json.loads((ROOT / "setup/catalog.json").read_text())
DISK = {"path": "/dev/nvme0n1", "size": 1_000_000_000_000, "name": "SSD", "found": []}
OK = {"mode": "desktop", "disk": "/dev/nvme0n1", "erase": "/dev/nvme0n1", "name": "Max", "user": "max", "password": "ganz geheim'\"$(id)", "apps": ["chrome", "netflix", "artcraft"], "windows": {"disk": 128, "ram": 6}, "crypt": True}
SRV = {**OK, "mode": "server", "apps": ["immich", "paperlessai"], "remote": "cloudflare", "domain": "ha.example.com"}


def load(name, path):
    s = importlib.util.spec_from_file_location(name, ROOT / path)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def plan(p=OK, **k):
    return check({**p, **k}, [DISK], CAT, 16)


def steps():
    seen = []
    return seen, lambda k=None, *a, **b: k and seen.append(k)


def test_plan_rejects():
    for bad in ({"erase": ""}, {"erase": "/dev/sda"}, {"disk": "/dev/sda"}, {"user": "root"}, {"user": "a b"}, {"user": "-rf"}, {"password": "kurz"}, {"password": "lang\ngenug123"}, {"name": "a:b"}, {"host": "a;b"},
                {"windows": {"disk": 990, "ram": 6}}, {"windows": {"disk": 128, "ram": 14}}, {"apps": ["nix"]}, {"mode": "x"}):
        with pytest.raises(Bad):
            plan(**bad)
    with pytest.raises(Bad):
        plan(SRV, domain="x; rm")


def test_dependencies():
    ids = [a["id"] for a in plan(SRV)["apps"]]
    assert ids[:2] == ["raidpool", "proxmox"] and ids.index("postgres") < ids.index("immich") and ids.index("paperless") < ids.index("paperlessai") and ids[-1] == "cloudflared"


def test_disks_skip_stick():
    raw = {"blockdevices": [
        {"path": "/dev/sda", "type": "disk", "size": 32e9, "tran": "usb", "ro": False, "rota": False, "mountpoints": [None], "children": [{"path": "/dev/sda1", "fstype": "iso9660", "mountpoints": ["/run/live/medium"]}]},
        {"path": "/dev/nvme0n1", "type": "disk", "size": 1e12, "ro": False, "rota": False, "model": "SSD  X", "mountpoints": [None], "children": [{"path": "/dev/nvme0n1p3", "fstype": "BitLocker", "mountpoints": [None]}]},
        {"path": "/dev/loop0", "type": "loop", "size": 1, "ro": True}, {"path": "/dev/zram0", "type": "disk", "size": 5e9, "ro": False}]}
    d = system.parse_disks(json.dumps(raw))
    assert [x["path"] for x in d] == ["/dev/nvme0n1"] and d[0]["found"] == ["Windows (BitLocker)"] and d[0]["name"] == "SSD X"


def test_desktop_run():
    run = system.Runner(dry=True)
    seen, step = steps()
    p = plan(ha=None)
    asyncio.run(desktop.install(p, run, step, CAT))
    assert seen == ["disk", "load", "unpack", "configure", "packages", "boot", "windows"]
    assert ["write", "/target/var/lib/raidpool-os/windows/auto"] in run.calls and any(desktop.LOADER in c and "load" in c for c in run.calls)
    flat = [" ".join(c) for c in run.calls]
    assert not any(p["password"] in x for x in flat)   # nie auf einer Kommandozeile
    disks = {w for c in run.calls for w in c if w.startswith("/dev/nvme") or w.startswith("/dev/sd")}
    assert disks <= {"/dev/nvme0n1", "/dev/nvme0n1p1", "/dev/nvme0n1p2", "/dev/nvme0n1p3"}
    order = [next(i for i, x in enumerate(flat) if k in x) for k in ("wipefs", "luksFormat", "mkfs.btrfs -qf -L raidpool", "curl", "unsquashfs", "useradd", "raidpool-os.deb", "update-initramfs", "grub-install", "umount -R")]
    assert order == sorted(order)
    assert ["write", "/target/usr/share/applications/raidpool-web-netflix.desktop"] in run.calls


def test_layers():
    assert desktop.layers(["filesystem.squashfs", "x.squashfs"]) == ["filesystem.squashfs"]
    assert desktop.layers(["minimal.standard.live.squashfs", "minimal.standard.squashfs", "minimal.squashfs", "minimal.de.squashfs", "vmlinuz"]) == ["minimal.squashfs", "minimal.standard.squashfs"]
    assert "/dev/mapper/raidpool / btrfs" in desktop.fstab({"boot": "b", "efi": "e", "root": "r"}, True)


def test_answer_and_first_boot(tmp_path):
    p = plan(SRV)
    a = tomllib.loads(proxmox.answer(p, "$6$abc$def"))
    assert a["disk-setup"]["disk-list"] == ["nvme0n1"] and a["global"]["root-password-hashed"] == "$6$abc$def" and a["first-boot"]["source"] == "from-iso"
    text = proxmox.first_boot(p, (ROOT / "server/raidpool-server.py").read_bytes())
    assert len(text) < 900_000 and p["password"] not in text
    f = tmp_path / "x.sh"
    f.write_text(text)
    subprocess.run(["bash", "-n", f], check=True)
    parts = re.findall(r"<<'X' \| gzip -d > (\S+)\n(.+?)\nX", text)
    cfg = json.loads(gzip.decompress(base64.b64decode(dict(parts)["/etc/raidpool-server/setup.json"])))
    assert cfg["password"] == p["password"] and cfg["domain"] == "ha.example.com"


def test_newest():
    h = "a" * 64
    assert proxmox.newest(f"{h}  proxmox-ve_9.9-1.iso\n{h}  proxmox-ve_9.10-1.iso\n{h}  proxmox-ve_10.0-1.iso\n{h}  proxmox-backup-server_9.99-1.iso\n")[1] == "proxmox-ve_9.10-1.iso"


def test_server_run():
    run = system.Runner(dry=True)
    seen, step = steps()
    p = plan(SRV)
    asyncio.run(proxmox.install(p, run, step, CAT))
    assert seen == ["load", "prepare", "handover"] and run.calls[-1][0] == "kexec"
    assert not any(p["password"] in x for c in run.calls for x in c)


def test_slugs_match_repos():
    import hashlib
    for a in CAT["server"]:
        if "repo" in a:
            assert hashlib.sha1(a["repo"].lower().encode()).hexdigest()[:8] == a["slug"].split("_")[0], a["id"]


def test_provision(tmp_path, monkeypatch):
    """Einrichtung gegen ein nachgebautes Home Assistant: Benutzer, Apps, ein Fehlschlag, Zugangsdaten danach gelöscht."""
    from aiohttp import web
    p = plan(SRV, apps=["immich", "gdrive", "music"])
    monkeypatch.setenv("RPS_CFG", str(tmp_path / "setup.json"))
    monkeypatch.setenv("RPS_STATE", str(tmp_path / "state.json"))
    m = load("rps", "server/raidpool-server.py")
    m.CFG.write_text("{}")
    log = []

    async def ws(q):
        s = web.WebSocketResponse()
        await s.prepare(q)
        await s.send_json({"type": "auth_required"})
        await s.receive_json()
        await s.send_json({"type": "auth_ok"})
        async for x in s:
            d = x.json()
            log.append((d["method"], d["endpoint"], d.get("data")))
            bad = "music" in d["endpoint"]
            r = {"/store": {"repositories": [{"slug": "db21ed7f"}]}, "/addons": {"addons": []}}.get(d["endpoint"], {})
            await s.send_json({"id": d["id"], "type": "result", "success": not bad, **({"error": {"message": "kein Platz"}} if bad else {"result": r})})
        return s

    async def go():
        a = web.Application()
        r = a.router
        r.add_get("/api/onboarding", lambda q: web.json_response([{"step": "user", "done": False}, {"step": "core_config", "done": False}]))
        r.add_post("/api/onboarding/users", lambda q: web.json_response({"auth_code": "c"}))
        r.add_post("/api/onboarding/core_config", lambda q: web.json_response({}))
        r.add_post("/auth/token", lambda q: web.json_response({"access_token": "t"}))
        r.add_get("/api/websocket", ws)
        run = web.AppRunner(a)
        await run.setup()
        site = web.TCPSite(run, "127.0.0.1", 0)
        await site.start()
        url = f"http://127.0.0.1:{site._server.sockets[0].getsockname()[1]}"
        j = m.Job({**{k: p[k] for k in ("name", "user", "password", "host", "restore", "remote", "domain")}, "apps": p["apps"]})

        async def nothing(*a):
            return url
        j.machine, j.wait = nothing, nothing
        await j.run()
        await run.cleanup()
        return j
    j = asyncio.run(go())
    st = {x["k"]: x["state"] for x in j.s["steps"]}
    assert st["a-immich"] == st["a-raidpool"] == "ok" and st["a-music"] == "bad" and j.s["done"] and not m.CFG.exists()
    paths = [x[1] for x in log]
    assert paths.index("/store/addons/db21ed7f_postgres_latest/install") < paths.index("/store/addons/db21ed7f_immich/install")
    assert ("post", "/store/repositories", {"repository": "https://github.com/alexbelgium/hassio-addons"}) not in log
    assert any("Google Drive" in t for t in j.s["todo"]) and "ganz geheim" not in j.page(None).text


def test_sizes():
    m = load("rps2", "server/raidpool-server.py")
    assert m.sizes(16000, 8, 800) == {"ram": 13312, "cores": 8, "disk": 560} and m.sizes(7800, 4, 90)["ram"] == 5120
    ova = lambda v: {"name": f"haos_ova-{v}.qcow2.xz", "browser_download_url": "u" + v, "digest": "sha256:ab"}  # noqa: E731
    rel = [{"prerelease": True, "assets": [ova("19.0.rc1")]}, {"assets": [{"name": "haos_rpi5-64-18.5.img.xz"}]}, {"assets": [ova("18.4")]}, {"assets": [ova("18.3")]}]
    assert m.pick(rel) == ("haos_ova-18.4.qcow2.xz", "u18.4", "ab")


def test_ha_auth():
    m = load("haauth", "desktop/lib/ha-auth.py")

    def fake(last):
        return lambda url, d: {"flow_id": "0" * 32} if url.endswith("login_flow") else last
    assert m.valid("h", "max", "x", fake({"type": "create_entry"})) and m.valid("h", "max", "x", fake({"type": "form", "step_id": "mfa"}))
    assert not m.valid("h", "max", "x", fake({"type": "form", "step_id": "init", "errors": {"base": "invalid_auth"}}))


def test_windows():
    sys.path.insert(0, str(ROOT / "desktop/lib"))
    import xml.dom.minidom
    m = load("win", "desktop/lib/windows.py")
    xml.dom.minidom.parseString(m.domain(6, 4, "/a/b&c.iso", "/d.qcow2"))
    assert "antworten.iso" in m.domain(6, 4, "/a.iso", "/d.qcow2", "/x/antworten.iso")
    x = m.answers('Max "M" <Test> & Co')
    xml.dom.minidom.parseString(x)
    assert "Eula" not in x and "ProductKey" not in x and "Max M Test &amp; Co" in x   # das bestätigt nur der Benutzer
    assert m.account("Benutzer") == "Mein PC" and m.account("") == "Mein PC" and m.account(" Max Muster. ") == "Max Muster" and "<Name>Benutzer<" not in m.answers("Benutzer")
    assert m.owner({"name": "Max"}) == "Max" and m.owner({"users": {"root": ""}}) == "root"
    assert m.choose({"Skus": [{"Id": 1, "Language": "English"}, {"Id": 2, "Language": "German"}]}) == "2"
    with pytest.raises(LookupError):
        m.choose(None, {"ProductDownloadOptions": [{"Uri": "https://example.com/Win11_x64.iso"}]})


def test_windows_boot(tmp_path, monkeypatch):
    """Taste drücken, bis wirklich vom Abbild geladen wird. Hängt die Maschine, neu starten. Läuft die Einrichtung schon, nichts tun."""
    m = load("win3", "desktop/lib/windows.py")
    (tmp_path / "windows.qcow2").touch()
    clock, calls, vm = [0.0], [], {"state": "shut off", "rd": 0, "since": 0.0, "miss": 1}

    def virsh(*a, ok=True):
        calls.append(a[0])
        if a[0] in ("start", "reset"):
            vm.update(state="running", since=clock[0])
            vm["miss"] -= a[0] == "reset"
        elif a[0] == "send-key" and 8 < clock[0] - vm["since"] < 13 and vm["miss"] <= 0:
            vm["rd"] += 500 << 20
        return vm["state"] if a[0] == "domstate" else f"sdb rd_bytes {vm['rd']}" if a[0] == "domblkstat" else ""
    monkeypatch.setattr(m, "DIR", tmp_path)
    monkeypatch.setattr(m, "virsh", virsh)
    monkeypatch.setattr(m, "launch", lambda *a: calls.append("viewer"))
    monkeypatch.setattr(m.time, "sleep", lambda s: clock.__setitem__(0, clock[0] + s))
    monkeypatch.setattr(m.time, "monotonic", lambda: clock[0])
    m.start()
    assert vm["rd"] and calls.count("reset") == 1 and calls.count("viewer") == 1
    calls.clear()
    m.start()   # wartet gerade auf Lizenz und Bedingungen
    assert "reset" not in calls and "send-key" not in calls and "viewer" in calls
    vm.update(rd=0, miss=0)
    calls.clear()
    m.start()   # läuft, hängt aber am Startbild
    assert calls.count("reset") == 1 and vm["rd"]


def test_windows_download(tmp_path, monkeypatch):
    """Ein abgebrochener Download geht an derselben Stelle weiter."""
    import http.server
    import threading
    monkeypatch.setenv("RPOS_WINDOWS", str(tmp_path))
    m, data, asked = load("win2", "desktop/lib/windows.py"), os.urandom(9 << 20), []

    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            a = int((self.headers.get("Range") or "bytes=0-")[6:-1])
            asked.append(a)
            self.send_response(206 if a else 200)
            self.send_header("Content-Length", str(len(data) - a))
            self.end_headers()
            self.wfile.write(data[a:])

        def log_message(self, *_):
            pass
    s = http.server.HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    m.find_link = lambda: f"http://127.0.0.1:{s.server_port}/x.iso"
    (tmp_path / "Windows11.iso.part").with_name("Windows11.part").write_bytes(data[:5 << 20])
    (tmp_path / "size").write_text(str(len(data)))
    assert m.fetch(True) and m.ISO.read_bytes() == data and asked == [5 << 20]
    s.shutdown()


def test_migrate(tmp_path, monkeypatch):
    m = load("pend", "desktop/lib/pending.py")
    m.LIST, m.WEB = tmp_path / "pending.json", tmp_path / "web.desktop"
    m.migrate()
    assert [a["id"] for a in json.loads(m.LIST.read_text())["apps"]] == ["brave"]
    m.WEB.touch()
    m.migrate()
    assert [a["how"] for a in json.loads(m.LIST.read_text())["apps"]] == ["brave", "swap"]
    with pytest.raises(ValueError):
        m.craft({"id": "../boese"})


def test_catalog():
    ids = {a["id"] for a in CAT["desktop"]}
    assert "libreoffice" not in ids and {"wordcraft", "gridcraft", "deckcraft", "chrome"} <= ids
    m = load("pend2", "desktop/lib/pending.py")
    assert {a["how"] for a in CAT["desktop"]} - {"web"} <= set(m.HOW)
    assert [a["id"] for a in plan(apps=["wordcraft"])["apps"]] == ["chrome", "artcraft", "wordcraft"]


def test_setup_guard():
    from aiohttp.test_utils import TestClient, TestServer
    from raidpool_setup.__main__ import Setup

    async def go():
        s = Setup(types.SimpleNamespace(demo=True, offline=False, slow=0, token_file=""))
        async with TestClient(TestServer(s.app())) as a, TestClient(TestServer(s.app())) as b:
            h = {"X-Setup": "1"}
            assert (await a.get("/api/disks", headers=h)).status == 409          # erst übernehmen
            assert (await a.post("/api/hello", json={})).status == 403           # ohne eigenen Kopf
            assert (await a.post("/api/hello", json={}, headers={**h, "Host": "boese.example.com"})).status == 403
            assert not (await (await b.post("/api/hello", json={"local": s.local}, headers=h)).json())["taken"] and not s.owner   # nur angesehen
            assert not (await (await a.post("/api/hello", json={"claim": True}, headers=h)).json())["taken"]
            assert (await a.get("/api/disks", headers=h)).status == 200
            r = await (await b.post("/api/hello", json={"take": True}, headers=h)).json()
            assert r["taken"] and "catalog" not in r and (await b.get("/api/disks", headers=h)).status == 409
            r = await (await b.post("/api/hello", json={"take": True, "local": s.local}, headers=h)).json()
            assert not r["taken"] and (await a.get("/api/disks", headers=h)).status == 409
            assert (await a.get("/../catalog.json")).status == 404
            s.seen -= 301                                                          # Verbindung abgerissen
            s.p["state"] = "run"
            assert (await (await a.post("/api/hello", json={"claim": True}, headers=h)).json())["taken"]
            s.p["state"] = "idle"
            assert not (await (await a.post("/api/hello", json={"claim": True}, headers=h)).json())["taken"]
    asyncio.run(go())


def test_net_parse():
    from raidpool_setup import net
    assert net.parse("enp1s0:ethernet:connected:Kabel\nwlan0:wifi:disconnected:\nlo:loopback:connected (externally):lo") == (True, "wlan0", "")
    assert net.parse("enp1s0:ethernet:unavailable:\nwlan0:wifi:connected:Mein\\:Netz") == (False, "wlan0", "Mein:Netz")
    assert net.Net.guest("10.42.0.17") and not net.Net.guest("192.168.1.5") and not net.Net.guest(None)


def test_net_flow(monkeypatch):
    """Hotspot auf, falsches Passwort bringt ihn zurück, richtiges schließt ihn, Kabel geht jederzeit."""
    from raidpool_setup import net
    st = {"lan": False, "con": "", "good": False}

    async def run(*c, ok=(0,), **k):
        t = " ".join(map(str, c))
        if t.startswith("nmcli -t -f DEVICE"):
            return f"eth0:ethernet:{'connected:Kabel' if st['lan'] else 'unavailable:'}\nwlan0:wifi:{'connected:' + st['con'] if st['con'] else 'disconnected:'}"
        if "SSID,SIGNAL" in t:
            return "Zuhause:80:WPA2\nRAIDPool OS Setup:99:WPA2"
        if "connection up " + net.AP in t:
            st["con"] = net.AP
        if "connection down" in t:
            st["con"] = ""
        if "up raidpool-wlan" in t:
            if not st["good"]:
                raise system.Failed("Secrets were required, but not provided")
            st["con"] = net.STA
        if c[0] == "curl" and not (st["lan"] or st["con"] == net.STA):
            raise system.Failed("offline")
        return ""

    async def quick(_):
        pass
    monkeypatch.setattr(net.asyncio, "sleep", quick)
    monkeypatch.setattr(system.Runner, "write", lambda *a, **k: None)
    run.write = lambda *a, **k: None

    async def go():
        n = net.Net(run, ["https://x/"], wait=0)
        await n.look()
        await n.hotspot()
        await n.look()
        assert n.ap and not n.online and [x["n"] for x in n.list] == ["Zuhause"] and n.state()["ap"]["k"] == ""
        await n.join("Zuhause", "falsch-falsch")
        assert n.ap and "Passwort" in n.error and not n.busy
        st["good"] = True
        await n.join("Zuhause", "richtig-richtig")
        assert n.online and not n.ap and not n.error and n.joined == "Zuhause"
        st.update(con="", good=False)
        await n.look()
        assert not n.online
        await n.hotspot()
        st["lan"] = True
        await n.look()
        assert n.online and n.lan and n.ap
    asyncio.run(go())


def test_captive(monkeypatch):
    from aiohttp.test_utils import TestClient, TestServer
    from raidpool_setup.__main__ import Setup

    async def go():
        s = Setup(types.SimpleNamespace(demo=True, offline=True, slow=0, token_file=""))
        async with TestClient(TestServer(s.app())) as c:
            probe = {"Host": "connectivitycheck.gstatic.com"}
            assert (await c.get("/generate_204", headers=probe, allow_redirects=False)).status == 403
            monkeypatch.setattr(s.net, "guest", lambda r: True)
            r = await c.get("/generate_204", headers=probe, allow_redirects=False)
            assert r.status == 302 and r.headers["Location"] == "http://10.42.0.1/"
            h = {"X-Setup": "1"}
            await c.post("/api/hello", json={"claim": True}, headers=h)
            r = await (await c.post("/api/wifi", json={"name": "Zuhause", "password": "geheim-geheim"}, headers=h)).json()
            assert r["moved"] and not s.owner
            assert b"<svg" in await (await c.get("/qr.svg")).read()
    asyncio.run(go())


def test_store_and_updates(tmp_path, monkeypatch):
    sys.path.insert(0, str(ROOT / "desktop/lib"))
    u, s = load("upd", "desktop/lib/update.py"), load("store", "desktop/lib/store.py")
    exec((ROOT / "tests/fake_flathub.py").read_text())
    s.ROOT = Path("/tmp/fh")

    async def go():
        st = s.Store()

        async def have():
            return {"org.gimp.GIMP"}
        st.installed = have
        r = await st.page()
        assert r["n"] == 10 and r["list"][0]["id"] == "com.spotify.Client" and next(x for x in r["list"] if x["n"] == "GIMP")["on"]
        assert [x["n"] for x in (await st.page("musik"))["list"]] == ["Spotify"] and [x["n"] for x in (await st.page(cat="own"))["list"]] == ["GIMP"]
        assert st.icon("org.gimp.GIMP.png") and not st.icon("../../etc/passwd")
        with pytest.raises(ValueError):
            await st.change("boese; rm -rf", True)
        # Dieselben Programme als Paket: am Eintrag erkennbar, einzeln wählbar, und was es nur so gibt, steht in der Suche
        s.fassung.YAML = [Path("/tmp/fh/yaml")]
        s.fassung.SNAPD = Path("/gibt/es/nicht")

        async def deb():
            return {"inkscape"}
        st.pak.da = deb
        ink = next(x for x in (await st.page("inkscape"))["list"] if x["id"] == "org.inkscape.Inkscape")
        assert ink["on"] and ink["art"] == "apt" and ink["app"] == "inkscape.desktop" and ink["mehr"]
        assert [x["id"] for x in (await st.page("gnumeric"))["list"]] == ["apt:gnumeric"]
        assert [(x["k"], x["on"]) for x in (await st.wahl("org.gimp.GIMP"))["list"]] == [("flatpak", True), ("apt", False)]
        for n in ("-o=x", "../x", "a b", "apt;id"):
            with pytest.raises(ValueError):
                await st.paket("org.gimp.GIMP", "apt", n, True)
    asyncio.run(go())
    k = load("paket", "desktop/lib/paket.py")
    k.files = lambda: [Path("/tmp/fh/yaml/universe_Components-amd64.yml.gz")]
    monkeypatch.setattr(k, "lauf", lambda *c: "Remv gnome-shell [46]\n" if "-s" in c else pytest.fail("darf nicht laufen"))
    for w in ("apt.raus.gimp", "apt.raus.gnome-shell", "apt.rein.bash", "snap.raus.snapd", "apt.rein.-oX", "deb.rein.gimp"):
        with pytest.raises(SystemExit):
            k.los(w)
    d = {"digest": "sha256:ab", "browser_download_url": "u"}
    rel = [{"assets": [{"name": "raidpool-os_0.2.0-0.15.1_all.deb", **d}, {"name": "raidpool-os_0.2.0-0.16.0_all.deb", **d}]}, {"draft": True, "assets": [{"name": "raidpool-os_9.0.0-1_all.deb", **d}]}, {"assets": [{"name": "raidpool-os_0.3.0-0.1.0_all.deb", "digest": None}]}]
    assert u.best(rel, u.OWN[0][3])["to"] == "0.2.0-0.16.0" and u.version("Avatar-0.4.7-linux.deb") == "0.4.7"
    x = u.system("Inst libc6 [2.39-0ubuntu8.13] (2.39-0ubuntu8.14 Ubuntu:24.04/noble-updates [amd64])\nInst neu (1.0 Ubuntu [amd64])\nConf libc6 (2)")
    assert x == [{"k": "sys", "id": "libc6", "n": "libc6", "from": "2.39-0ubuntu8.13", "to": "2.39-0ubuntu8.14"}]


def test_kalender(tmp_path, monkeypatch):
    """Serien auf dem Laptop, Ändern auf dem Server, und ohne Verbindung bleibt der letzte Stand."""
    from datetime import datetime, timedelta
    from types import SimpleNamespace as N
    monkeypatch.setenv("TMPDIR", str(tmp_path))
    sys.path[:0] = [str(ROOT / "desktop/lib"), str(ROOT / "tests")]
    import importlib
    import fake_kal, kalender  # noqa: E401
    fake_kal, kalender = importlib.reload(fake_kal), importlib.reload(kalender)
    fake_kal.faelsche(kalender.Kalender)
    k = kalender.Kalender(N(stand={}), tmp_path / "kalender.json")
    h = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    a, z = kalender.ms((h - timedelta(days=40)).astimezone()), kalender.ms((h + timedelta(days=90)).astimezone())

    class Q(dict):
        query, d = {}, None
        async def json(self): return self.d  # noqa: E704

    def zeige(**q):
        r = Q(mit={"refresh": "x"})
        r.query = {"a": str(q.pop("a", a)), "z": str(q.pop("z", z)), **q}
        return json.loads(asyncio.run(k.zeige(r)).body)

    def tu(**d):
        r = Q(mit={"refresh": "x"})
        r.d = d
        asyncio.run(k.tu(r))
    iso = lambda d: d.strftime("%Y-%m-%dT%H:%M")  # noqa: E731
    r = zeige()
    assert [c["id"] for c in r["cals"]][0] == "lokal" and len(r["cals"]) == 5 and not r["off"]
    u = next(e for e in r["l"] if e["n"] == "Urlaub")
    assert u["voll"] and datetime.fromtimestamp(u["s"] / 1000).hour == 0
    # Auf dem Laptop: monatlich am 31. fällt in kurzen Monaten aus; einzelne und alle folgenden lassen sich löschen
    t = datetime(2026, 1, 31, 9)
    tu(cal="lokal", neu={"n": "Ablesen", "s": iso(t), "e": iso(t + timedelta(hours=1)), "rule": "FREQ=MONTHLY"})
    jahr = {"a": kalender.ms(datetime(2026, 1, 1).astimezone()), "z": kalender.ms(datetime(2027, 1, 1).astimezone())}
    nur = lambda: [e for e in zeige(**jahr)["l"] if e["cal"] == "lokal"]  # noqa: E731
    assert [datetime.fromtimestamp(e["s"] / 1000).month for e in nur()] == [1, 3, 5, 7, 8, 10, 12]
    x = nur()
    tu(alt={"cal": "lokal", "uid": x[1]["uid"], "rid": x[1]["rid"], "was": "nur"})
    tu(alt={"cal": "lokal", "uid": x[4]["uid"], "rid": x[4]["rid"], "was": "ab"})
    assert [datetime.fromtimestamp(e["s"] / 1000).month for e in nur()] == [1, 5, 7]
    # Server: in der Serie nur einer, ein anderer Kalender heißt neu anlegen und dann löschen
    s = [e for e in zeige()["l"] if e["uid"] == "serie"]
    tu(alt={**{f: s[3][f] for f in ("cal", "uid", "rid")}, "was": "nur"})
    assert len([e for e in zeige()["l"] if e["uid"] == "serie"]) == len(s) - 1
    zahn = {"cal": "calendar.familie", "uid": "zahn", "rid": "", "was": "alle"}
    fake_kal.LOG.clear()
    tu(cal="calendar.arbeit", alt=zahn, neu={"n": "Zahnarzt", "s": iso(h), "e": iso(h + timedelta(hours=1))})
    assert [x[0] for x in fake_kal.LOG] == ["calendar/event/create", "calendar/event/delete"]
    with pytest.raises(ValueError):
        tu(cal="calendar.feiertage", neu={"n": "x", "s": iso(h), "e": iso(h + timedelta(hours=1))})
    with pytest.raises(ValueError):
        tu(cal="lokal", neu={"n": "x", "s": iso(h), "e": iso(h)})
    # Ohne Verbindung: derselbe Stand, der eigene Kalender geht weiter, der Server nicht
    voll = {(e["n"], e["s"]) for e in zeige()["l"]}
    fake_kal.AUS.touch()
    k2, k = k, kalender.Kalender(N(stand={}), tmp_path / "kalender.json")
    r = zeige()
    assert r["off"] and {(e["n"], e["s"]) for e in r["l"]} == voll
    with pytest.raises(ValueError):
        tu(cal="calendar.familie", neu={"n": "x", "s": iso(h), "e": iso(h + timedelta(hours=1))})
    tu(cal="lokal", neu={"n": "Unterwegs", "s": iso(h), "e": iso(h + timedelta(days=1)), "voll": True})
    assert [e["n"] for e in zeige(q="unterw")["l"]] == ["Unterwegs"]


def test_post(tmp_path, monkeypatch):
    """Mail: ohne Verbindung lesbar, Änderungen und Gesendetes warten, Entwürfe gehen nicht verloren."""
    start = Path(os.environ.get("RPOS_START") or ROOT.parent / "raidpool/raidpool_start/app")
    if not (start / "mail.py").is_file():
        pytest.skip("Startseite fehlt")
    import threading
    from types import SimpleNamespace as N
    import aiohttp
    monkeypatch.setenv("TMPDIR", str(tmp_path))
    sys.path[:0] = [str(ROOT / "tests"), str(ROOT / "desktop/lib"), str(start)]
    import importlib
    import fake_gmail, mail, post  # noqa: E401
    fake_gmail = importlib.reload(fake_gmail)
    srv = fake_gmail.los(0)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    monkeypatch.setattr(mail, "API", f"http://127.0.0.1:{srv.server_port}/")
    monkeypatch.setattr(post, "SPAET", 0)
    U = {"k": "ich", "refresh": "x", "mail": True}

    async def user(s):
        s.update(tube="ich", boss=True)
        return U

    async def token(u):
        return "x"

    async def go():
        async with aiohttp.ClientSession() as http:
            app = N(tube=N(user=user, token=token, setup=lambda: {"id": "a"}), http=http, session=lambda q: q["mit"], sessions=N(live={}, all={}), allein={})
            app.mail = mail.Mail(app)
            p = post.Post(app, tmp_path / "mail")
            S = {"id": "s"}

            async def hol(was, **q):
                f = post.Frage(S, **q)
                f.method = "GET"
                return json.loads((await p.gehe(f, was)).body)

            async def tu(**d):
                f = post.Frage(S, d)
                f.method = "POST"
                return json.loads((await p.gehe(f, "")).body)

            async def schub(): await p.schiebe(S, U, p.hier(U))  # noqa: E704
            assert (await hol("", alt=1))["leer"]
            l = (await hol(""))["list"]
            assert l[0]["subject"] == "Urlaub 2026" and l[0]["new"] and l[0]["file"] and len(l) == 40
            assert (await hol("stand", full=1))["n"] == 2
            t = await hol("t", id=l[0]["id"])
            r = next(x for x in l if x["subject"].startswith("Deine Rechnung"))
            m = (await hol("t", id=r["id"]))["list"][0]
            b = await p.brief(U, m["id"])
            assert m["far"] and "42,00" in b and "böse" not in b and "<script" not in b
            # ohne Verbindung
            fake_gmail.AUS.touch()
            assert (await hol("t", id=l[0]["id"]))["off"] and await p.brief(U, m["id"]) == b
            assert [x["subject"] for x in (await hol("", q="rechnung"))["list"]] == ["Deine Rechnung ist da"]
            await tu(do="archive", ids=[r["id"]])
            await tu(send={"to": "Anna <anna@example.com>", "subject": "Hallo", "text": "Gruß", "files": [{"pfad": str(ROOT / "README.md"), "n": "Lies mich.md"}], "reply": ""})
            await schub()
            x = await hol("")
            assert x["off"] and r["id"] not in [z["id"] for z in x["list"]]
            x = await hol("stand")
            assert x["off"] and x["warten"] == 1 and len(x["aus"]) == 1 and x["n"] == 1
            with pytest.raises(ValueError):
                await tu(send={"to": "keine adresse", "text": "x"})
            # wieder da: beides geht raus, in der richtigen Reihenfolge
            fake_gmail.AUS.unlink()
            p2 = post.Post(app, tmp_path / "mail")   # auch nach einem Neustart
            p.p = {}
            p = p2
            await schub()
            assert [z[1].split("/")[-1] for z in fake_gmail.LOG] == ["modify", "send"] and "Lies mich.md" in fake_gmail.LOG[-1][3] and not p.hier(U)["warte"]
            assert not list((tmp_path / "mail/ich/aus").iterdir())
            # Antwort bleibt in der Unterhaltung, Anhang aus einer anderen Mail
            n = t["list"][-1]
            await tu(send={"to": "anna@example.com", "subject": "Re: Urlaub 2026", "text": "Gut", "reply": n["id"], "files": [{"von": n["id"], "p": n["files"][0]["p"], "n": "Plan.pdf"}]})
            await schub()
            assert fake_gmail.LOG[-1][2]["threadId"] == t["id"] and "In-Reply-To" in fake_gmail.LOG[-1][3] and "Plan.pdf" in fake_gmail.LOG[-1][3]
            # Entwurf von Gmail weiterschreiben, senden räumt ihn dort weg
            e = (await hol("", box="DRAFT"))["list"]
            d = await hol("entwurf", id=e[0]["id"])
            assert d["gid"] == "r1" and d["to"] == "Ben <ben@example.com>" and d["text"].strip() == "Das muss noch"
            assert len((await hol("", box="DRAFT"))["list"]) == 1
            await tu(send={**d, "text": "Fertig"})
            await schub()
            await schub()
            assert not fake_gmail.DRAFTS and not (await hol("", box="DRAFT"))["list"]
            # Datei mit böswilligem Namen landet im gewählten Ordner
            z = await tu(anhang={"id": n["id"], "p": n["files"][0]["p"], "n": "../../x/Plan.pdf", "ziel": str(tmp_path / "ziel")})
            assert Path(z["pfad"]).parent == tmp_path / "ziel"
            with pytest.raises(ValueError):
                await p.anhang(S, U, "../..", "x")
            assert (await hol("leute", q="ann"))["l"][0]["a"] == "anna@example.com"
    asyncio.run(go())
    srv.shutdown()


def test_claude(tmp_path, monkeypatch):
    """Zugang für Claude: aus heißt aus, fremde Einträge bleiben, Zugangsdaten erscheinen nicht, nichts lässt sich ausführen."""
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path))
    sys.path.insert(0, str(ROOT / "desktop/lib"))
    import importlib
    import claude, mcp  # noqa: E401
    claude, mcp = importlib.reload(claude), importlib.reload(mcp)
    ask = lambda n, a={}: mcp.answer({"id": 1, "method": "tools/call", "params": {"name": n, "arguments": a}})  # noqa: E731
    assert ask("geraet")["isError"] and not claude.state()["look"]
    claude.APP.parent.mkdir(parents=True)
    claude.APP.write_text('{"theme": "x", "mcpServers": {"anderer": {"command": "a"}}}')
    claude.look(True)
    d = json.loads(claude.APP.read_text())
    assert d["theme"] == "x" and set(d["mcpServers"]) == {"anderer", "RAIDPool OS"}
    t = ask("geraet")["content"][0]["text"]
    assert "## USB" in t and "## Kameras" in t
    assert ask("protokoll", {"bereich": "-f /etc/shadow"})["isError"] and ask("befehl")["isError"]
    assert len(mcp.answer({"id": 1, "method": "tools/list"})["tools"]) == 4 and mcp.answer({"id": 1, "method": "x"}) is None
    s = mcp.clean("Authorization: Bearer abcdefgh1234 password=geheim https://max:geheim@nas.example.com token: 'geheim' eyJhbGciOiJIUzI1.geheim.geheim")
    assert "geheim" not in s and "abcdefgh1234" not in s
    claude.look(False)
    assert ask("updates")["isError"] and list(json.loads(claude.APP.read_text())["mcpServers"]) == ["anderer"]
    claude.APP.write_text("kaputt")
    try:
        claude.look(True)
        raise AssertionError
    except ValueError:
        assert claude.APP.read_text() == "kaputt" and not claude.ON.exists()


def test_geraete(tmp_path, monkeypatch):
    """Kameras und Fingerleser: Farbformat zählt nur bei geprüften Modellen als Infrarot, Tastfelder sind keine Leser."""
    sys.path.insert(0, str(ROOT / "desktop/lib"))
    import face, geraete  # noqa: E401
    assert face.infrared("Dell Webcam WB7022", {b"NV12"}, "413c:c015") and not face.infrared("Dell Webcam WB7022", {b"MJPG", b"NV12"}, "413c:c015")
    # Die ersten Bilder der Dell WB7022 sind farbig. Sie dürfen weder zählen noch die Kamera aussortieren
    np = pytest.importorskip("numpy")
    grey, red = np.full((48, 64, 3), 90, "uint8"), np.dstack([np.full((48, 64), x, "uint8") for x in (20, 60, 200)])
    for start, want in ([red] * 4 + [grey] * 3, 3), ([red] * 400, 0):
        class Cap:
            left = list(start)
            def isOpened(self): return bool(self.left)  # noqa: E704
            def read(self): return True, self.left.pop(0)  # noqa: E704
            def release(self): pass  # noqa: E704
        monkeypatch.setitem(sys.modules, "cv2", type("cv2", (), {"VideoCapture": staticmethod(lambda *a: Cap()), "CAP_V4L2": 200}))
        assert len(list(face.frames([{"dev": "x", "plain": True}], __import__("time").monotonic() + 5))) == want
    assert not face.infrared("Webcam", {b"NV12"}, "1234:5678") and face.infrared("Integrated IR", {b"YUYV"}) and face.infrared("x", {b"GREY"})
    for n, (v, p, name) in enumerate([("0a5c", "5843", "58200"), ("0a5c", "21e8", "Bluetooth"), ("06cb", "00f9", ""), ("04f3", "3000", "Touchpad"), ("27c6", "533c", "")]):
        d = tmp_path / f"1-{n}"
        d.mkdir()
        for k, x in (("idVendor", v), ("idProduct", p), ("product", name)):
            (d / k).write_text(x + "\n")
    l = geraete.fingers(tmp_path)
    assert [x["id"] for x in l] == ["0a5c:5843", "06cb:00f9", "27c6:533c"] and l[0]["pkg"] and not l[2]["pkg"]
