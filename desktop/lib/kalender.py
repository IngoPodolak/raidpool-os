"""Kalender für das eigene Programm: alle Kalender aus Home Assistant und einer, der nur auf diesem Laptop liegt.
Was einmal geladen war, bleibt hier gespeichert und ist auch ohne Netz da. Ändern geht bei Kalendern des Servers nur mit Verbindung."""
import asyncio
import json
import re
import time
import uuid
from datetime import date, datetime, timedelta, timezone

import aiohttp
from aiohttp import web

HIER = "lokal"
NEU, WEG, MUSTER = 1, 2, 4   # was ein Kalender in Home Assistant kann: anlegen, löschen, ändern
WIE = {"DAILY", "WEEKLY", "MONTHLY", "YEARLY"}
NETZ = (aiohttp.ClientError, asyncio.TimeoutError, OSError)


def zeit(x):
    """ISO-Angabe → (Zeitpunkt hier, ganztägig)"""
    if re.fullmatch(r"\d{4}-\d\d-\d\d", x):
        return datetime.fromisoformat(x).astimezone(), True
    return datetime.fromisoformat(x.replace("Z", "+00:00")).astimezone(), False


def ms(d):
    return int(d.timestamp() * 1000)


def termin(cal, e):
    """Antwort von Home Assistant → das, was das Programm zeigt. Tage ganztägiger Termine bleiben Tage, egal in welcher Zeitzone."""
    a, z = e["start"], e["end"]
    s, voll = zeit(a.get("date") or a["dateTime"])
    t, _ = zeit(z.get("date") or z["dateTime"])
    if t <= s:
        t = s + (timedelta(days=1) if voll else timedelta(minutes=1))
    text = re.sub(r"<[^>]+>", "", re.sub(r"<br\s*/?>|</p>", "\n", e.get("description") or "")).strip()
    return {"cal": cal, "n": e.get("summary") or "Ohne Titel", "d": text, "l": e.get("location") or "", "voll": voll, "s": ms(s), "e": ms(t),
            "uid": e.get("uid") or "", "rid": e.get("recurrence_id") or "", "rule": e.get("rrule") or ""}


def regel(r):
    d = dict(x.split("=", 1) for x in (r or "").replace("RRULE:", "").split(";") if "=" in x)
    return d if d.get("FREQ") in WIE else {}


def weiter(d, wie, n):
    """Die n-te Wiederholung. Gibt es den Tag nicht (31. April, 29. Februar), fällt sie aus."""
    if wie in ("DAILY", "WEEKLY"):
        return d + timedelta(days=n * (7 if wie == "WEEKLY" else 1))
    m = d.year * 12 + d.month - 1 + n * (12 if wie == "YEARLY" else 1)
    try:
        return d.replace(year=m // 12, month=m % 12 + 1)
    except ValueError:
        return None


def serie(x, a, z):
    """Termine eines Eintrags dieses Laptops zwischen a und z (datetime ohne Zone, Ortszeit)."""
    s, e = datetime.fromisoformat(x["s"]), datetime.fromisoformat(x["e"])
    r, lang = regel(x.get("rule")), e - s
    bis = datetime.fromisoformat(x["bis"]) if x.get("bis") else None
    schritt = max(1, int(r.get("INTERVAL", 1))) if r else 1
    for n in range(0, 20000):
        d = weiter(s, r["FREQ"], n * schritt) if r else s
        if d and (d >= z or bis and d >= bis):
            return
        if d and d + lang > a and d.isoformat() not in x.get("ohne", []):
            yield {"cal": HIER, "n": x["n"], "d": x.get("d", ""), "l": x.get("l", ""), "voll": bool(x.get("voll")), "s": ms(d.astimezone()), "e": ms((d + lang).astimezone()),
                   "uid": x["uid"], "rid": d.isoformat() if r else "", "rule": x.get("rule", "")}
        if not r:
            return


class Kalender:
    def __init__(self, app, datei, weg=()):
        self.app, self.datei, self.aus = app, datei, (*NETZ, *weg)   # weg: die Anmeldung gilt nicht mehr
        try:
            self.d = json.loads(datei.read_text())
        except (OSError, ValueError):
            self.d = {}
        self.d.setdefault("eigen", [])
        self.d.setdefault("cals", [])
        self.d.setdefault("fenster", {})
        self.kann = {}
        self.stand = 0

    def halte(self):
        neu = self.datei.with_suffix(".neu")
        neu.write_text(json.dumps(self.d, ensure_ascii=False))
        neu.chmod(0o600)
        neu.replace(self.datei)

    def netz(self, request):
        """Anmeldung bei Home Assistant, falls es eine gibt."""
        s = request["mit"]
        return s if "refresh" in s else None

    async def hole(self, s, pfad, **p):
        t = await self.app.token(s)
        async with self.app.http.get(self.app.o["intern"] + "/api/" + pfad, params=p, headers={"Authorization": "Bearer " + t}, timeout=aiohttp.ClientTimeout(total=25)) as r:
            r.raise_for_status()
            return await r.json()

    async def kalender(self, s, neu=False):
        if neu or time.time() - self.stand > 600 or not self.d["cals"]:
            l = await self.hole(s, "calendars")

            async def eins(c):
                try:
                    a = (await self.hole(s, "states/" + c["entity_id"]))["attributes"]
                except (*self.aus, KeyError):
                    a = {}
                return {"id": c["entity_id"], "n": c.get("name") or c["entity_id"], "kann": int(a.get("supported_features") or 0)}
            self.d["cals"] = sorted(await asyncio.gather(*map(eins, l)), key=lambda c: c["n"].lower())
            self.stand = time.time()
        return self.d["cals"]

    def alle(self):
        return [{"id": HIER, "n": "Auf diesem Laptop", "kann": NEU | WEG | MUSTER}, *self.d["cals"]]

    def gemerkt(self, a, z, weg=()):
        """Was von früheren Abfragen in diesem Zeitraum liegt, das Neueste gewinnt."""
        da, out = set(), []
        for f in sorted(self.d["fenster"].values(), key=lambda f: -f["t"]):
            for e in f["l"]:
                k = (e["cal"], e["uid"], e["s"], e["n"])
                # Ein neueres Fenster, das diese Zeit ganz abdeckt, weiß es besser: dort Gelöschtes bleibt weg
                if k in da or e["e"] <= a or e["s"] >= z or e["cal"] in weg or any(g["t"] > f["t"] and g["a"] <= e["s"] and g["z"] >= e["e"] and e["cal"] in g["cals"] for g in self.d["fenster"].values()):
                    continue
                da.add(k)
                out.append(e)
        return out

    def hier(self, a, z):
        x, y = (datetime.fromtimestamp(v / 1000) for v in (a, z))
        return [t for e in self.d["eigen"] for t in serie(e, x, y)]

    async def zeige(self, request):
        """Termine zwischen a und z (Millisekunden). Mit alt=1 sofort das Gespeicherte, mit q die Suche."""
        q = request.query
        a, z, wort = int(q["a"]), int(q["z"]), q.get("q", "").lower().split()
        if not 0 < z - a < 3 * 366 * 864e5:
            raise ValueError("Zeitraum zu groß")
        s, off, fehlt = self.netz(request), False, []
        if s and not q.get("alt"):
            try:
                cals = await self.kalender(s, bool(q.get("neu")))
                start, ende = (datetime.fromtimestamp(v / 1000, timezone.utc).isoformat().replace("+00:00", "Z") for v in (a, z))

                async def eins(c):
                    try:
                        return [termin(c["id"], e) for e in await self.hole(s, "calendars/" + c["id"], start=start, end=ende)]
                    except (*self.aus, KeyError, ValueError):
                        fehlt.append(c["id"])
                        return []
                l = [e for t in await asyncio.gather(*map(eins, cals)) for e in t]
                if not (cals and len(fehlt) == len(cals)):
                    gut = [c["id"] for c in cals if c["id"] not in fehlt]
                    F = self.d["fenster"]
                    F[f"{a}|{z}"] = {"t": time.time(), "a": a, "z": z, "cals": gut, "l": l}
                    for k in sorted(F, key=lambda k: -F[k]["t"])[40:]:
                        del F[k]
                    l += self.gemerkt(a, z, gut)
                    self.halte()
                else:
                    off, l = True, self.gemerkt(a, z)
            except self.aus:
                off, l = True, self.gemerkt(a, z)
        else:
            l = self.gemerkt(a, z) if self.d["cals"] else []
        l = l + self.hier(a, z)
        if wort:
            l = [e for e in l if all(w in f"{e['n']} {e['l']} {e['d']}".lower() for w in wort)]
        w = self.app.stand.get("s") or {}
        return web.json_response({"cals": self.alle(), "l": sorted(l, key=lambda e: (e["s"], not e["voll"])), "off": off, "server": bool(s), "fehlt": [c["n"] for c in self.d["cals"] if c["id"] in fehlt],
                                  "an": w.get("cals") or {}, "farbe": w.get("calc") or {}}, headers={"Cache-Control": "no-store"})

    # ---- Ändern ----

    def lies(self, d):
        """Eingabe des Programms prüfen: Ortszeit wie 2026-05-04T09:00, ganztägig nur der Tag, das Ende zählt dann nicht mehr dazu."""
        voll, n = bool(d.get("voll")), str(d.get("n") or "").strip()[:500]
        if not n:
            raise ValueError("Der Termin braucht einen Titel")
        if voll:
            s, e = (datetime.combine(date.fromisoformat(d[k][:10]), datetime.min.time()) for k in ("s", "e"))
        else:
            s, e = (datetime.fromisoformat(d[k]).replace(tzinfo=None) for k in ("s", "e"))
        if e <= s:
            raise ValueError("Das Ende liegt vor dem Beginn")
        r = regel(d.get("rule"))
        return {"n": n, "l": str(d.get("l") or "").strip()[:500], "d": str(d.get("d") or "").strip()[:8000], "voll": voll, "s": s, "e": e, "rule": ";".join(f"{k}={v}" for k, v in r.items()) if r else ""}

    async def sende(self, s, typ, **d):
        if not s:
            raise ValueError("Dafür braucht es die Verbindung zu deinem Server")
        try:
            up = await self.app.ws(s)
            try:
                await up.send_json({"id": 1, "type": typ, **d})
                while True:
                    r = await up.receive_json(timeout=25)
                    if r.get("id") == 1 and r.get("type") == "result":
                        break
            finally:
                await up.close()
        except (*self.aus, TypeError):
            raise ValueError("Dein Server ist gerade nicht erreichbar") from None
        if not r.get("success"):
            raise ValueError((r.get("error") or {}).get("message") or "Home Assistant hat das abgelehnt")

    async def lege(self, s, cal, x, alt=None):
        if cal == HIER:
            self.d["eigen"].append({**x, "s": x["s"].isoformat(), "e": x["e"].isoformat(), "uid": uuid.uuid4().hex})
            return
        def sag(d): return d.date().isoformat() if x["voll"] else d.astimezone().isoformat()  # noqa: E704
        e = {"summary": x["n"], "dtstart": sag(x["s"]), "dtend": sag(x["e"]), **({"description": x["d"]} if x["d"] else {}), **({"location": x["l"]} if x["l"] else {}), **({"rrule": x["rule"]} if x["rule"] else {})}
        if alt:
            await self.sende(s, "calendar/event/update", entity_id=cal, uid=alt["uid"], event=e, **({"recurrence_id": alt["rid"]} if alt.get("rid") and alt.get("was") != "alle" else {}), **({"recurrence_range": "THISANDFUTURE"} if alt.get("was") == "ab" else {}))
        else:
            await self.sende(s, "calendar/event/create", entity_id=cal, event=e)

    async def nimm(self, s, alt):
        """Termin entfernen. was: nur (dieser eine), ab (dieser und alle danach), alle (die ganze Serie)"""
        cal, uid, rid, was = alt["cal"], alt["uid"], alt.get("rid") or "", alt.get("was") or "nur"
        if cal == HIER:
            x = next((e for e in self.d["eigen"] if e["uid"] == uid), None)
            if not x:
                raise ValueError("Diesen Termin gibt es nicht mehr")
            if not x.get("rule") or was == "alle" or was == "ab" and rid <= x["s"]:
                self.d["eigen"].remove(x)
            elif was == "ab":
                x["bis"] = rid
            else:
                x.setdefault("ohne", []).append(rid)
            return
        if not uid:
            raise ValueError("Dieser Kalender lässt das Löschen nicht zu")
        await self.sende(s, "calendar/event/delete", entity_id=cal, uid=uid, **({"recurrence_id": rid} if rid and was != "alle" else {}), **({"recurrence_range": "THISANDFUTURE"} if rid and was == "ab" else {}))

    async def tu(self, request):
        """{neu: Termin, cal} legt an, {alt: Termin} entfernt, beides zusammen ändert."""
        d, s = await request.json(), self.netz(request)
        alt, cal = d.get("alt"), d.get("cal")
        kann = {c["id"]: c["kann"] for c in self.alle()}
        x = self.lies(d["neu"]) if d.get("neu") else None
        if x and alt and cal == alt["cal"] != HIER and kann.get(cal, 0) & MUSTER:
            await self.lege(s, cal, x, alt)
        else:
            if alt and not kann.get(alt["cal"], 0) & WEG:
                raise ValueError("Dieser Kalender lässt keine Änderungen zu")
            if x:
                if not kann.get(cal, 0) & NEU:
                    raise ValueError("Dieser Kalender nimmt keine Termine an")
                await self.lege(s, cal, x)   # erst das Neue, dann das Alte: So geht bei einem Fehler nichts verloren
            if alt:
                await self.nimm(s, alt)
        if alt:
            for f in self.d["fenster"].values():
                f["l"] = [e for e in f["l"] if not (e["cal"] == alt["cal"] and e["uid"] == alt["uid"] and (alt.get("was") in ("alle", "ab") or e["rid"] == (alt.get("rid") or "")))]
        self.halte()
        return web.json_response({"ok": True})

    async def immer(self):
        """Läuft mit dem Dienst mit: Die nächsten Wochen liegen dadurch immer frisch auf diesem Gerät."""
        while True:
            await asyncio.sleep(40)
            s = next((s for i, s in reversed(list(self.app.sessions.live.items())) if i in self.app.sessions.all), None)
            if s:
                h = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
                try:
                    await self.zeige(Anfrage(s, a=ms((h - timedelta(days=40)).astimezone()), z=ms((h + timedelta(days=120)).astimezone())))
                except Exception:  # noqa: BLE001, S110  der nächste Lauf kommt
                    pass
            await asyncio.sleep(900)


class Anfrage(dict):
    """Eine Anfrage von innen."""

    def __init__(self, s, **q):
        super().__init__(mit=s)
        self.query = {k: str(v) for k, v in q.items()}
