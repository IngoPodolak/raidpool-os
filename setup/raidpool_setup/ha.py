"""Anmeldung an einem vorhandenen Home Assistant. Das Passwort geht nur dorthin."""
import re
from urllib.parse import urlsplit

import aiohttp

from .plan import Bad


def origin(url):
    url = str(url or "").strip()
    u = urlsplit(url if "://" in url else "https://" + url)
    if u.scheme not in ("http", "https") or not u.hostname or u.username:
        raise Bad("Bitte die Adresse von Home Assistant eingeben, z. B. https://ha.example.com")
    return f"{u.scheme}://{u.netloc}"


async def login(http, client, url, user="", password="", flow="", code=""):
    base = origin(url)
    try:
        if not flow:
            async with http.post(base + "/auth/login_flow", json={"client_id": client, "handler": ["homeassistant", None], "redirect_uri": client + "auth/callback"}) as r:
                if r.status != 200:
                    raise Bad("Unter dieser Adresse antwortet kein Home Assistant")
                flow = (await r.json())["flow_id"]
            send = {"username": user, "password": password}
        else:
            if not re.fullmatch(r"[0-9a-f]{32}", str(flow)):
                raise Bad("Bitte noch einmal von vorn")
            send = {"code": code}
        async with http.post(f"{base}/auth/login_flow/{flow}", json={"client_id": client, **send}) as r:
            if r.status != 200:
                raise Bad("Home Assistant hat die Anmeldung abgelehnt")
            j = await r.json()
        if j.get("type") == "form" and j.get("step_id") == "mfa" and not j.get("errors"):
            return {"flow": j["flow_id"]}
        if j.get("type") != "create_entry":
            raise Bad("Der Code stimmt nicht" if code else "Benutzername oder Passwort stimmt nicht")
        async with http.post(base + "/auth/token", data={"grant_type": "authorization_code", "code": j["result"], "client_id": client}) as r:
            r.raise_for_status()
            t = await r.json()
        async with http.ws_connect(base.replace("http", "ws", 1) + "/api/websocket") as ws:
            await ws.receive_json(timeout=10)
            await ws.send_json({"type": "auth", "access_token": t["access_token"]})
            await ws.receive_json(timeout=10)
            await ws.send_json({"id": 1, "type": "auth/current_user"})
            me = (await ws.receive_json(timeout=10)).get("result") or {}
        return {"url": base, "user": user, "name": me.get("name") or user, "admin": bool(me.get("is_admin")), "refresh": t["refresh_token"]}
    except (aiohttp.ClientError, TimeoutError, KeyError, ValueError, TypeError) as e:
        if isinstance(e, Bad):
            raise
        raise Bad("Home Assistant ist unter dieser Adresse nicht erreichbar") from None
