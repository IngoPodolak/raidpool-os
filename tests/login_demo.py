"""Startseite des Laptops mit einem nachgebauten Home Assistant hinter einem strengen Vermittler. Für login.mjs."""
import asyncio, json, os, sys, tempfile  # noqa: E401
from pathlib import Path
T = Path(tempfile.mkdtemp())
HOST = "127.0.0.2:18123"
(T / "c.json").write_text(json.dumps({"ha": f"http://{HOST}"}))
os.environ.update(XDG_DATA_HOME=str(T), RPOS_CONFIG=str(T / "c.json"), HOME=str(T))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import osserver as o  # noqa: E402
from aiohttp import web  # noqa: E402


async def state(): return {"battery": 82, "charging": False, "net": {"kind": "wifi", "name": "Zuhause"}, "volume": 45, "mute": False}  # noqa: E704
o.state = state


async def up(q):
    if q.host != HOST:
        q.transport.close()
        return web.Response()
    if q.path == "/api/websocket":
        w = web.WebSocketResponse()
        await w.prepare(q)
        await w.send_json({"type": "auth_required", "ha_version": "2026.12"})
        await w.receive_json()
        await w.send_json({"type": "auth_ok", "ha_version": "2026.12"})
        async for m in w:
            d = json.loads(m.data)
            for x in d if isinstance(d, list) else [d]:
                r = {"entities": []} if "for_display" in x["type"] else {"name": "Max", "is_admin": True, "id": "1"} if x["type"] == "auth/current_user" else [] if "list" in x["type"] else {}
                await w.send_json({"id": x["id"], "type": "result", "success": True, "result": r})
        return w
    if q.path == "/auth/login_flow":
        return web.json_response({"flow_id": "f" * 32})
    if q.path.startswith("/auth/login_flow/"):
        good = (await q.json()).get("password") == "richtig"
        return web.json_response({"type": "create_entry", "result": "code"} if good else {"type": "form", "step_id": "init", "errors": {"base": "invalid_auth"}})
    if q.path == "/auth/token":
        return web.json_response({"access_token": "a", "refresh_token": "r", "expires_in": 1800})
    return web.json_response({})


async def main():
    a = web.Application()
    a.router.add_route("*", "/{p:.*}", up)
    r = web.AppRunner(a)
    await r.setup()
    await o.site(r, "127.0.0.2", 18123).start()
    s = o.OsStart()
    print(s.key, s.sessions.create("r"), flush=True)
    await s.run()
asyncio.run(main())
