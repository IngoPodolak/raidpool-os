"""JDownloader im Fenster des Laptops.

Seine Webseite lässt sich nur von der Startseite auf dem eigenen Server einbetten, und Browser geben eingebetteten fremden Seiten keine Cookies.
Darum reicht dieser Dienst sie unter einer eigenen Adresse auf diesem Laptop weiter und meldet den Benutzer mit seinem Zugang von Home Assistant an.
Erreichbar ist das nur von diesem Gerät, nur mit dem Schlüssel der Startseite, und nur für eine Seite unter derselben Domain wie Home Assistant."""
import hmac
import logging
from urllib.parse import urlencode, urlsplit

import aiohttp
from aiohttp import web

DROP = {"connection", "keep-alive", "te", "trailers", "transfer-encoding", "upgrade", "host", "content-length", "cookie", "origin", "referer", "authorization", "forwarded",
        "sec-fetch-site", "sec-fetch-dest", "sec-fetch-mode", "sec-fetch-user"}
BACK = {"connection", "keep-alive", "transfer-encoding", "content-length", "set-cookie", "content-security-policy", "x-frame-options", "strict-transport-security", "location", "alt-svc"}


def allowed(url, ha):
    """Nur https, und nur Nachbarn von Home Assistant: ha.example.com erlaubt jd.example.com, aber nicht example.com oder fremde Seiten."""
    try:
        u, h = urlsplit(url), urlsplit(ha)
        port = u.port
    except ValueError:
        return ""
    home = (h.hostname or "").partition(".")[2]
    if u.scheme != "https" or h.scheme != "https" or u.username or u.password or port not in (None, 443) or "." not in home or not u.hostname or u.hostname == h.hostname:
        return ""
    return f"https://{u.hostname}" if u.hostname.endswith("." + home) else ""


class Nebenan:
    def __init__(self, port, base, key):
        self.port, self.base, self.key = port, base, key
        self.here = f"http://localhost:{port}"
        self.target, self.http, self.who = "", None, None

    async def start(self):
        app = web.Application(client_max_size=64 << 20)
        app.router.add_route("*", "/{p:.*}", self.pass_on)
        self.runner = web.AppRunner(app, access_log=None, auto_decompress=False, shutdown_timeout=2)
        await self.runner.setup()
        await web.TCPSite(self.runner, "127.0.0.1", self.port).start()

    async def forget(self):
        self.target, self.who = "", None
        if self.http:
            await self.http.close()
            self.http = None

    async def open(self, url, ha, who, token):
        """Seite vorbereiten und anmelden. who ist die Sitzung der Startseite: Meldet sich jemand anderes an, beginnt alles neu."""
        t = allowed(url, ha)
        if not t:
            raise ValueError("Diese Seite gehört nicht zu deinem Server")
        if (t, who) != (self.target, self.who):
            await self.forget()
            self.http = aiohttp.ClientSession(auto_decompress=False, timeout=aiohttp.ClientTimeout(total=None, connect=10, sock_read=120))
            self.target, self.who = t, who
        async with self.http.get(t + "/api/ich", headers={"Accept-Encoding": "identity"}, allow_redirects=False) as r:
            j = await r.json(content_type=None) if r.status == 200 else {}
        if j.get("anmeldung") and not j.get("angemeldet"):
            async with self.http.post(t + "/api/startkarte", headers={"Authorization": "Bearer " + await token(), "Accept-Encoding": "identity"}, allow_redirects=False) as r:
                card = (await r.json(content_type=None)).get("karte") if r.status == 200 else ""
            if not card:
                logging.warning("JDownloader nimmt die Anmeldung nicht an (%s)", r.status)
                return ""
            async with self.http.get(t + "/von-start?" + urlencode({"karte": card}), headers={"Sec-Fetch-Site": "same-site"}, allow_redirects=False):
                pass   # die Sitzung liegt jetzt in den Cookies dieser Verbindung, der Browser sieht sie nie
        return self.here + "/"

    async def pass_on(self, q):
        if q.host != f"localhost:{self.port}" or not hmac.compare_digest(q.cookies.get("rpos", ""), self.key):
            raise web.HTTPForbidden(text="Nur für RAIDPool OS")
        if q.method not in ("GET", "HEAD") and q.headers.get("Origin") != self.here:
            raise web.HTTPForbidden(text="Anfrage von einer fremden Seite abgelehnt")
        if not self.http or not self.target:
            raise web.HTTPServiceUnavailable(text="Bitte in der Startseite neu öffnen")
        head = {k: v for k, v in q.headers.items() if k.lower() not in DROP and not k.lower().startswith(("x-forwarded", "cf-"))}
        head |= {"Sec-Fetch-Site": "same-origin", "Sec-Fetch-Dest": q.headers.get("Sec-Fetch-Dest", "empty"), "Referer": self.target + "/"}
        if q.method not in ("GET", "HEAD"):
            head["Origin"] = self.target
        try:
            async with self.http.request(q.method, self.target + q.raw_path, headers=head, data=await q.read() if q.body_exists else None, allow_redirects=False) as r:
                out = web.StreamResponse(status=r.status)
                for k, v in r.headers.items():
                    if k.lower() not in BACK:
                        out.headers.add(k, v)
                out.headers["Content-Security-Policy"] = f"frame-ancestors 'self' {self.base}"
                if to := r.headers.get("Location"):
                    out.headers["Location"] = to.removeprefix(self.target) if to.startswith(self.target + "/") else to
                await out.prepare(q)
                if q.method != "HEAD":
                    async for part in r.content.iter_chunked(128 << 10):
                        await out.write(part)
                await out.write_eof()
                return out
        except (aiohttp.ClientError, TimeoutError) as e:
            logging.warning("JDownloader: %s", type(e).__name__)
            raise web.HTTPBadGateway(text="JDownloader antwortet nicht") from None
