"""Mail für das eigene Programm. Gelesen und verschickt wird über dieselbe Schnittstelle wie auf der Startseite (mail.py), dazu kommt hier:
Was einmal geladen war, bleibt auf diesem Laptop. Änderungen und fertige Mails warten in einer Schlange, bis wieder Verbindung da ist."""
import asyncio
import base64
import json
import mimetypes
import re
import time
import uuid
from email.utils import formataddr, getaddresses
from pathlib import Path
from urllib.parse import urlencode

import aiohttp
import mail as M
from aiohttp import web

NETZ = (aiohttp.ClientError, asyncio.TimeoutError, OSError)
SPAET = 7            # so viele Sekunden lässt sich das Senden zurücknehmen
PLATZ = 400 << 20    # so viel darf auf dem Laptop liegen
KOERBE = {"INBOX", "STARRED", "SENT", "DRAFT", "ALL", "SPAM", "TRASH"}
TUN = {*M.DO, "trash", "untrash"}


class Frage(dict):
    """Eine Anfrage an mail.py von hier aus."""

    def __init__(self, s, d=None, mid="", part="", **q):
        super().__init__(mit=s)
        self.query, self.match_info, self._d = {k: str(v) for k, v in q.items() if v}, {"id": mid, "part": part}, d

    async def json(self):
        return self._d


def leer():
    return {"box": {}, "stand": {}, "warte": [], "entw": {}, "leute": {}}


def wende(p, do, ids):
    """Eine Änderung sofort in allen gemerkten Listen zeigen."""
    ids = set(ids)
    for k, b in p["box"].items():
        for r in b["l"]:
            if r["id"] not in ids:
                continue
            if do in ("read", "unread") and r["new"] != (do == "unread"):
                r["new"] = do == "unread"
                if k == "INBOX" and "n" in p["stand"]:
                    p["stand"]["n"] = max(0, p["stand"]["n"] + (1 if r["new"] else -1))
            if do in ("star", "unstar"):
                r["star"] = do == "star"
        weg = {"archive": k == "INBOX", "trash": k != "TRASH", "spam": k != "SPAM", "inbox": k == "SPAM", "untrash": k == "TRASH", "unstar": k == "STARRED"}.get(do)
        if weg:
            if k == "INBOX" and "n" in p["stand"]:
                p["stand"]["n"] = max(0, p["stand"]["n"] - sum(r["id"] in ids and r["new"] for r in b["l"]))
            b["l"] = [r for r in b["l"] if r["id"] not in ids]


class Post:
    def __init__(self, app, ort, weg=()):
        self.app, self.ort, self.aus = app, ort, (*NETZ, *weg)
        self.p, self.zu, self.wach, self.letzter = {}, {}, asyncio.Event(), None
        ort.mkdir(parents=True, exist_ok=True, mode=0o700)
        try:
            self.wer = json.loads((ort / "wer.json").read_text())
        except (OSError, ValueError):
            self.wer = {}

    # ---- Wer und was liegt hier ----

    def schreib(self, f, t):
        f.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        n = f.with_name(f.name + ".neu")
        n.write_bytes(t if isinstance(t, bytes) else t.encode())
        n.chmod(0o600)
        n.replace(f)

    async def user(self, s):
        """Ohne Netz lässt sich der Benutzer nicht erfragen, dann gilt, wer es bei dieser Anmeldung zuletzt war."""
        i = s.get("id")
        try:
            u = await self.app.tube.user(s)
        except self.aus:
            if i not in self.wer:
                raise ValueError("Dein Server ist gerade nicht erreichbar") from None
            s["tube"], s["boss"] = self.wer[i]
            u = await self.app.tube.user(s)
        if i and self.wer.get(i) != [s["tube"], s["boss"]]:
            self.wer = {i: [s["tube"], s["boss"]]}
            self.schreib(self.ort / "wer.json", json.dumps(self.wer))
        return u

    def hier(self, u):
        k = u["k"]
        if k not in self.p:
            try:
                self.p[k] = {**leer(), **json.loads((self.ort / k / "post.json").read_text())}
            except (OSError, ValueError):
                self.p[k] = leer()
        return self.p[k]

    def halte(self, u):
        self.schreib(self.ort / u["k"] / "post.json", json.dumps(self.p[u["k"]], ensure_ascii=False))

    def datei(self, u, art, name):
        if not re.fullmatch(r"[\w.-]{1,90}", name) or ".." in name:
            raise ValueError("Ungültige Anfrage")
        return self.ort / u["k"] / art / name

    async def frag(self, f, s, *a, **k):
        r = await f(Frage(s, *a, **k))
        return json.loads(r.body)

    # ---- Anfragen des Programms ----

    async def gehe(self, q, was):
        s = q["mit"]
        u = await self.user(s)
        p = self.hier(u)
        self.letzter = s
        if q.method == "POST":
            return web.json_response(await self.tu(s, u, p, await q.json()))
        f = {"": self.liste, "stand": self.stand, "t": self.faden, "leute": self.leute, "entwurf": self.entwurf}.get(was)
        if f:
            return web.json_response(await f(s, u, p, q.query), headers={"Cache-Control": "no-store"})
        if was == "b":
            return M.Mail.frame(await self.brief(u, q.query["id"]), q.query.get("img"))
        if was == "f":
            f, art = await self.anhang(s, u, q.query["id"], q.query["p"])
            return web.FileResponse(f, headers={"Content-Type": art if art in ("image/png", "image/jpeg", "image/gif", "image/webp") else "application/octet-stream", "Cache-Control": "private, max-age=600"})
        raise web.HTTPNotFound()

    async def stand(self, s, u, p, q):
        out = {"warten": sum(w["art"] == "tu" for w in p["warte"]), "aus": self.ausgang(p), "entw": len(p["entw"])}
        if q.get("alt"):
            return {**p["stand"], **out, "alt": True}
        try:
            r = await self.frag(self.app.mail.state, s, full=q.get("full"))
            p["stand"] = r
            self.halte(u)
            return {**r, **out}
        except self.aus:
            return {**p["stand"], **out, "off": True}

    @staticmethod
    def an(d):
        return [n or a for n, a in getaddresses([d.get("to") or d.get("cc") or d.get("bcc") or ""]) if a] or ["Noch kein Empfänger"]

    def eigene(self, p):
        """Entwürfe dieses Laptops als Zeilen der Liste."""
        return [{"id": "e:" + i, "from": self.an(d), "addr": "", "subject": d.get("subject") or "(ohne Betreff)", "text": " ".join(d.get("text", "").split())[:160], "at": d["at"], "n": 1, "new": False, "star": False,
                 "file": bool(d.get("files"))} for i, d in sorted(p["entw"].items(), key=lambda x: -x[1]["at"])]

    def ausgang(self, p):
        return [{"id": "w:" + w["id"], "from": self.an(w["d"]), "addr": "", "subject": w["d"].get("subject") or "(ohne Betreff)", "text": w.get("fehler") or ("Wird gleich gesendet" if w["ab"] > time.time() else "Wartet auf die Verbindung"),
                 "at": int(w["ab"]), "n": 1, "new": False, "star": False, "file": bool(w["d"].get("files")), "fehler": bool(w.get("fehler"))} for w in p["warte"] if w["art"] == "send"]

    async def liste(self, s, u, p, q):
        box, wort, seite = q.get("box") or "INBOX", q.get("q", ""), q.get("page", "")
        if box == "AUS":
            return {"list": self.ausgang(p), "next": ""}
        da, vorn = p["box"].get(box), self.eigene(p) if box == "DRAFT" and not wort and not seite else []
        alt = {"list": vorn + (da["l"] if da else []), "next": da["next"] if da else "", "alt": True, "leer": not da}
        if wort:
            w, gab = wort.lower().split(), {}
            for b in p["box"].values():
                for r in b["l"]:
                    if all(x in f"{' '.join(r['from'])} {r['addr']} {r['subject']} {r['text']}".lower() for x in w):
                        gab[r["id"]] = r
            alt = {"list": sorted(gab.values(), key=lambda r: -r["at"]), "next": "", "alt": True, "leer": not gab}
        if q.get("alt"):
            return alt
        if not u.get("refresh") or not u.get("mail"):
            return {**alt, "zu": True}
        try:
            await self.schiebe(s, u, p)
            r = await self.frag(self.app.mail.list, s, box=box, q=wort, page=seite, n=q.get("n") or 40)
        except self.aus:
            return {**alt, "off": True}
        for z in r["list"]:
            if z["addr"]:
                p["leute"][z["addr"].lower()] = z["from"][0]
        if not wort and not seite:
            p["box"][box] = {"l": r["list"], "next": r["next"], "t": time.time()}
            for w in p["warte"]:
                if w["art"] == "tu":
                    wende(p, w["do"], w["ids"])
            r["list"] = p["box"][box]["l"]
        elif da and not wort:   # geblättert: bis zu 400 Zeilen bleiben da
            kennt = {x["id"] for x in da["l"]}
            da["l"] = (da["l"] + [x for x in r["list"] if x["id"] not in kennt])[:400]
            da["next"] = r["next"]
        for k in list(p["leute"])[:-3000]:
            del p["leute"][k]
        self.halte(u)
        gid = {d.get("tid") for d in p["entw"].values()}
        return {**r, "list": vorn + [x for x in r["list"] if not (vorn and x["id"] in gid)]}

    async def faden(self, s, u, p, q):
        f = self.datei(u, "t", q["id"])
        if q.get("alt"):
            return json.loads(f.read_text()) if f.is_file() else {"leer": True}
        try:
            d = await self.frag(self.app.mail.thread, s, mid=q["id"])
        except self.aus:
            if f.is_file():
                return {**json.loads(f.read_text()), "off": True}
            raise ValueError("Diese Mail war noch nicht auf dem Laptop. Dafür braucht es eine Verbindung") from None
        self.schreib(f, json.dumps(d, ensure_ascii=False))
        for m in d["list"]:
            for n, a in [m["from"], *m["to"], *m["cc"]]:
                if a and (n or a.lower() not in p["leute"]):
                    p["leute"][a.lower()] = n
        return d

    async def brief(self, u, mid):
        """HTML einer Mail. Sie ändert sich nie, was hier liegt, gilt."""
        f = self.datei(u, "b", mid)
        if f.is_file():
            return f.read_text()
        try:
            s = await self.app.mail.html(u, mid, lambda m, p: "/x/os/mit/mail/f?" + urlencode({"id": m, "p": p}))
        except self.aus:
            return "<p>Der Inhalt dieser Mail war noch nicht auf dem Laptop.</p>"
        self.schreib(f, s)
        return s

    async def anhang(self, s, u, mid, part):
        f = self.datei(u, "f", mid + "_" + part)
        art = f.with_name(f.name + ".art")
        if not f.is_file() or not art.is_file():
            try:
                r = await self.app.mail.file(Frage(s, mid=mid, part=part, i=1))
            except self.aus:
                raise ValueError("Dieser Anhang war noch nicht auf dem Laptop. Dafür braucht es eine Verbindung") from None
            self.schreib(f, r.body)
            self.schreib(art, r.content_type)
        return f, art.read_text()

    async def leute(self, s, u, p, q):
        """Vorschläge beim Schreiben: gemerkte Adressen sofort, mit mehr=1 auch die Kontakte bei Google."""
        w, out = q.get("q", "").lower().split(), {}
        for a, n in reversed(list(p["leute"].items())):
            if w and all(x in f"{n} {a}".lower() for x in w) and not re.search(r"no-?reply|donotreply", a):
                out[a] = {"n": n, "a": a}
        if q.get("mehr"):
            try:
                for c in (await self.frag(self.app.mail.people, s, q=q.get("q", "")))["list"]:
                    if c["mail"]:
                        out[c["mail"].lower()] = {"n": c["n"], "a": c["mail"]}
            except (*self.aus, ValueError):
                pass
        return {"l": list(out.values())[:8]}

    async def entwurf(self, s, u, p, q):
        """Einen Entwurf zum Weiterschreiben holen: von hier, aus dem Ausgang oder von Gmail."""
        art, _, i = q["id"].partition(":")
        if art == "e" and i in p["entw"]:
            return {**p["entw"][i], "id": i}
        if art == "w":
            w = next((w for w in p["warte"] if w["id"] == i), None)
            if not w or w.get("laeuft"):
                raise ValueError("Diese Mail ist schon unterwegs")
            p["warte"].remove(w)
            d = {**w["d"], "at": int(time.time())}
            p["entw"][i] = d
            self.halte(u)
            return {**d, "id": i}
        t = await self.app.mail.call(u, "threads/" + re.sub(r"[^\w-]", "", q["id"]), params={"format": "full"})
        m = next((m for m in reversed(t["messages"]) if "DRAFT" in m.get("labelIds", [])), None)
        if not m:
            raise ValueError("Diesen Entwurf gibt es nicht mehr")
        l = await self.app.mail.call(u, "drafts", params={"maxResults": "200"})
        gid = next((x["id"] for x in l.get("drafts", []) if x["message"]["id"] == m["id"]), "")
        h = m["payload"]
        text = M.text_of(h, "text/plain") or re.sub(r"<[^>]+>", "", re.sub(r"(?i)<br\s*/?>|</(p|div)>", "\n", M.clean(M.text_of(h, "text/html"))))
        vor = next((x["id"] for x in reversed(t["messages"]) if "DRAFT" not in x.get("labelIds", [])), "")
        d = {**{k: ", ".join(formataddr(x) for x in getaddresses([M.head(h, k)]) if x[1]) for k in ("to", "cc", "bcc")}, "subject": M.head(h, "subject"), "text": text.replace("\r\n", "\n"), "gid": gid, "tid": t["id"], "reply": vor, "at": int(time.time()),
             "files": [{"von": m["id"], "p": x.get("partId", ""), "n": x["filename"], "s": x["body"].get("size", 0), "t": x.get("mimeType", "")} for x in M.walk(h) if x.get("filename")]}
        i = uuid.uuid4().hex[:12]
        p["entw"][i] = d
        self.halte(u)
        return {**d, "id": i}

    # ---- Ändern ----

    def lies(self, d):
        out = {k: str(d.get(k) or "")[:n] for k, n in (("to", 8000), ("cc", 8000), ("bcc", 8000), ("subject", 300), ("text", 200000), ("reply", 40), ("gid", 60), ("tid", 40))}
        out["files"] = [{k: f[k] for k in ("pfad", "von", "p", "n", "s", "t") if k in f} for f in d.get("files") or []][:20]
        return out

    async def tu(self, s, u, p, d):
        if "do" in d:
            ids = [str(x) for x in d["ids"]][:100]
            echt = [i for i in ids if M.ID.fullmatch(i)]
            if d["do"] == "trash":   # Entwürfe, die nur hier liegen
                for i in ids:
                    x = p["entw"].pop(i[2:], None) if i.startswith("e:") else None
                    if x and x.get("gid"):
                        p["warte"].append({"id": uuid.uuid4().hex[:12], "art": "weg", "gid": x["gid"], "ab": 0})
                    if i.startswith("w:"):
                        p["warte"] = [w for w in p["warte"] if w["id"] != i[2:]]
            if d["do"] not in TUN and not re.fullmatch(r"[+-](Label_[\w-]{1,60})", d["do"]):
                raise ValueError("Unbekannte Aktion")
            if echt:
                wende(p, d["do"], echt)
                for i in echt:
                    self.app.mail.seen.pop((u["k"], i), None)
                p["warte"].append({"id": uuid.uuid4().hex[:12], "art": "tu", "do": d["do"], "ids": echt, "ab": 0})
            r = {"ok": True}
        elif "send" in d:
            x, i = self.lies(d["send"]), str(d["send"].get("id") or "") or uuid.uuid4().hex[:12]
            await self.app.mail.build(u, {**x, "files": [], "reply": ""})   # stimmen die Adressen?
            for f in x["files"]:
                if f.get("pfad"):   # die Datei kann bis zum Senden verschwinden
                    o = self.datei(u, "aus", uuid.uuid4().hex)
                    self.schreib(o, Path(f["pfad"]).read_bytes())
                    f["pfad"] = str(o)
            p["entw"].pop(i, None)
            p["warte"].append({"id": i, "art": "send", "d": x, "ab": time.time() + SPAET})
            asyncio.get_running_loop().call_later(SPAET + .2, self.wach.set)
            r = {"ok": True, "id": "w:" + i}
        elif "entwurf" in d:
            x, i = self.lies(d["entwurf"]), str(d["entwurf"].get("id") or "") or uuid.uuid4().hex[:12]
            if not re.fullmatch(r"\w{1,40}", i):
                raise ValueError("Ungültige Anfrage")
            p["entw"][i] = {**x, "at": int(time.time()), "neu": True}
            r = {"ok": True, "id": i}
        elif "anhang" in d:   # zum Öffnen oder Behalten ablegen, mit seinem richtigen Namen
            a = d["anhang"]
            f, _ = await self.anhang(s, u, str(a["id"]), str(a["p"]))
            n = re.sub(r'[/\\\x00-\x1f]', "_", str(a.get("n") or "Anhang")).lstrip(".")[:180] or "Anhang"
            ziel = Path(a["ziel"]) if a.get("ziel") else self.ort / u["k"] / "auf" / f.name
            ziel.mkdir(parents=True, exist_ok=True)
            z, k = ziel / n, 1
            while z.exists() and a.get("ziel"):
                z, k = ziel / f"{Path(n).stem} ({k}){Path(n).suffix}", k + 1
            await asyncio.to_thread(lambda: z.write_bytes(f.read_bytes()))
            return {"ok": True, "pfad": str(z)}
        else:
            raise ValueError("Unbekannte Aktion")
        self.halte(u)
        self.wach.set()
        return r

    async def packe(self, s, u, d):
        """Anhänge eines Entwurfs einsammeln, aus Dateien oder aus einer anderen Mail."""
        out = []
        for f in d["files"]:
            if f.get("von"):
                g, art = await self.anhang(s, u, f["von"], f["p"])
            else:
                g, art = Path(f["pfad"]), mimetypes.guess_type(f["n"])[0]
            try:
                out.append({"n": f["n"], "t": art or "application/octet-stream", "d": base64.b64encode(await asyncio.to_thread(g.read_bytes)).decode()})
            except OSError:
                raise ValueError(f"„{f['n']}“ ist nicht mehr da") from None
        return {**d, "files": out}

    async def schiebe(self, s, u, p):
        """Die Schlange abarbeiten. Ohne Verbindung bleibt alles stehen, was Gmail ablehnt, hält den Rest nicht auf."""
        async with self.zu.setdefault(u["k"], asyncio.Lock()):
            G = self.app.mail
            for w in [w for w in p["warte"] if w["ab"] <= time.time() and not w.get("fehler")]:
                if w not in p["warte"]:
                    continue
                w["laeuft"] = True
                try:
                    if w["art"] == "tu":
                        if w["do"][0] in "+-":
                            for i in w["ids"]:
                                await G.call(u, f"threads/{i}/modify", "POST", body={"addLabelIds" if w["do"][0] == "+" else "removeLabelIds": [w["do"][1:]]})
                        else:
                            await self.frag(G.change, s, {"ids": w["ids"], "do": w["do"]})
                    elif w["art"] == "weg":
                        await G.call(u, "drafts/" + w["gid"], "DELETE")
                    else:
                        await G.call(u, "messages/send", "POST", body=await G.build(u, await self.packe(s, u, w["d"])))
                        for f in w["d"]["files"]:
                            if f.get("pfad", "").startswith(str(self.ort)):
                                Path(f["pfad"]).unlink(missing_ok=True)
                        if w["d"].get("gid"):
                            p["warte"].append({"id": uuid.uuid4().hex[:12], "art": "weg", "gid": w["d"]["gid"], "ab": 0})
                    p["warte"].remove(w)
                except self.aus:
                    return
                except ValueError as e:
                    if w["art"] == "send":
                        w["fehler"] = str(e)
                    else:
                        p["warte"].remove(w)
                finally:
                    w.pop("laeuft", None)
                    self.halte(u)
            for d in list(p["entw"].values()):   # geänderte Entwürfe auch bei Gmail ablegen, aber nicht bei jedem Buchstaben
                if d.get("neu") and time.time() - d["at"] > 20:
                    try:
                        b = {"message": await G.build(u, await self.packe(s, u, d), draft=True)}
                        r = await G.call(u, "drafts" + ("/" + d["gid"] if d.get("gid") else ""), "PUT" if d.get("gid") else "POST", body=b)
                        d.update(gid=r["id"], tid=r["message"]["threadId"])
                        d.pop("neu", None)
                    except self.aus:
                        return
                    except ValueError:
                        d.pop("neu", None)
                    self.halte(u)

    async def immer(self):
        """Läuft mit: schickt Wartendes ab und hält die neuesten Mails auf dem Laptop."""
        n = 0
        while True:
            try:
                await asyncio.wait_for(self.wach.wait(), 45)
            except TimeoutError:
                n += 1
            self.wach.clear()
            s = self.letzter or next((s for i, s in reversed(list(self.app.sessions.live.items())) if i in self.app.sessions.all), None) or self.app.allein
            try:
                u = await self.user(s)
                if not u.get("refresh") or not u.get("mail"):
                    continue
                p = self.hier(u)
                await self.schiebe(s, u, p)
                if n % 7 == 1:
                    n += 1
                    await self.vorrat(s, u, p)
            except Exception:  # noqa: BLE001, S110  der nächste Lauf kommt
                pass

    async def vorrat(self, s, u, p):
        r = await self.liste(s, u, p, {"box": "INBOX"})
        if r.get("off"):
            return
        for z in r["list"][:40]:
            f = self.datei(u, "t", z["id"])
            if f.is_file() and f.stat().st_mtime > z["at"]:
                continue
            d = await self.faden(s, u, p, {"id": z["id"]})
            for m in d["list"]:
                if m["html"]:
                    await self.brief(u, m["id"])
            await asyncio.sleep(.4)
        self.halte(u)
        await asyncio.to_thread(self.fege, u)

    def fege(self, u):
        l = sorted(((f.stat().st_mtime, f.stat().st_size, f) for a in ("t", "b", "f", "auf") for f in (self.ort / u["k"] / a).rglob("*") if f.is_file()), key=lambda x: -x[0])
        n = 0
        for _, g, f in l:
            n += g
            if n > PLATZ:
                f.unlink(missing_ok=True)
