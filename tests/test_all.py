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
    assert seen == ["disk", "load", "unpack", "configure", "packages", "boot"]
    flat = [" ".join(c) for c in run.calls]
    assert not any(p["password"] in x for x in flat)   # nie auf einer Kommandozeile
    disks = {w for c in run.calls for w in c if w.startswith("/dev/nvme") or w.startswith("/dev/sd")}
    assert disks <= {"/dev/nvme0n1", "/dev/nvme0n1p1", "/dev/nvme0n1p2", "/dev/nvme0n1p3"}
    order = [next(i for i, x in enumerate(flat) if k in x) for k in ("wipefs", "luksFormat", "mkfs.ext4 -qF -L raidpool", "curl", "unsquashfs", "useradd", "raidpool-os.deb", "update-initramfs", "grub-install", "umount -R")]
    assert order == sorted(order)
    assert ["write", "/target/usr/share/applications/raidpool-web-netflix.desktop"] in run.calls


def test_layers():
    assert desktop.layers(["filesystem.squashfs", "x.squashfs"]) == ["filesystem.squashfs"]
    assert desktop.layers(["minimal.standard.live.squashfs", "minimal.standard.squashfs", "minimal.squashfs", "minimal.de.squashfs", "vmlinuz"]) == ["minimal.squashfs", "minimal.standard.squashfs"]
    assert "/dev/mapper/raidpool / ext4" in desktop.fstab({"boot": "b", "efi": "e", "root": "r"}, True)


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
    import xml.dom.minidom
    m = load("win", "desktop/lib/windows.py")
    xml.dom.minidom.parseString(m.domain(6, 4, "/a/b&c.iso", "/d.qcow2"))
    assert m.choose({"Skus": [{"Id": 1, "Language": "English"}, {"Id": 2, "Language": "German"}]}) == "2"
    with pytest.raises(LookupError):
        m.choose(None, {"ProductDownloadOptions": [{"Uri": "https://example.com/Win11_x64.iso"}]})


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
