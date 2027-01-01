"""Der Avatar nutzt die Anmeldung des Laptops mit. Echter Dienst, echtes Avatar-Programm, nachgestelltes Home Assistant.
Aufruf: RPOS_START=<raidpool_start/app> python3 tests/konto_check.py <Ordner desktop aus IngoPodolak/Avatar>"""
import asyncio, json, os, subprocess, sys, tempfile, time  # noqa: E401
from pathlib import Path

T, AV = Path(tempfile.mkdtemp()), sys.argv[1]
(T / "c.json").write_text(json.dumps({"ha": "http://127.0.0.1:18123"}))
(T / "run").mkdir(mode=0o700)
E = {**os.environ}
os.environ.update(XDG_DATA_HOME=str(T), RPOS_CONFIG=str(T / "c.json"), HOME=str(T))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import aiohttp  # noqa: E402
import osserver as o  # noqa: E402
BAD = []


def is_(t, v):
    print("ok  " if v else "FEHL", t, flush=True)
    v or BAD.append(t)


def links():
    f = T / "av/state.log"
    return f.read_text() if f.exists() else ""


async def main():
    s = o.OsStart()
    cookie = s.sessions.create("r")
    job = asyncio.create_task(s.run())
    await asyncio.sleep(3)
    U, K = "http://localhost:8790/x/os/avatar", {"X-RAIDPool-Key": s.key}
    p = subprocess.Popen(["xvfb-run", "-a", "-s", "-screen 0 1600x900x24", "node", "test/fake.js", str(T / "av"), "node_modules/electron/dist/electron", ".", "--no-sandbox", "--hidden", "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--lang=de"],
                         cwd=AV, env={**E, "XDG_DATA_HOME": str(T), "XDG_RUNTIME_DIR": str(T / "run"), "XDG_CURRENT_DESKTOP": "raidpool:GNOME", "AVATAR_TEST_STAY": "1", "AVATAR_TEST_FRESH": "1"}, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    async with aiohttp.ClientSession() as h:
        async def code(**k):
            async with h.get(U, **k) as r:
                return r.status
        await asyncio.sleep(6)
        is_("Ohne Schlüssel kein Zugang", await code() == 403)
        is_("Cookie allein reicht nicht", await code(headers={"Cookie": f"rpos={s.key}; {s.cookie}={cookie}"}) == 403)
        is_("Noch niemand angemeldet", await code(headers=K) == 401)
        is_("Avatar wartet still", '"link":"up"' not in links())
        async with h.get("http://localhost:8790/x/me", headers={"Cookie": f"{s.cookie}={cookie}"}) as r:
            await r.read()
        is_("Nach der Anmeldung am Laptop gibt es einen Zugang", await code(headers=K) == 200)
        end = time.time() + 45
        while time.time() < end and '"link":"up"' not in links():
            await asyncio.sleep(1)
        is_("Der Avatar verbindet sich damit von selbst", '"link":"up"' in links())
        c = json.loads((T / "av/profile/config.json").read_text())
        is_("und speichert den Zugang nicht", c.get("url") == "http://127.0.0.1:18123" and not c.get("login"))
    p.terminate()
    job.cancel()
    subprocess.run(["pkill", "-f", str(T / "av")])
asyncio.run(main())
raise SystemExit(bool(BAD))
