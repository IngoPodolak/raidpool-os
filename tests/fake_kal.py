"""Nachgestellte Kalender von Home Assistant: fälsche(Kalender) tauscht nur die Leitung zum Server aus, alles andere bleibt echt.
Liegt die Datei AUS da, ist der Server nicht erreichbar."""
import os
import uuid
from datetime import datetime, timedelta
from pathlib import Path

import aiohttp

AUS = Path(os.environ.get("TMPDIR", "/tmp")) / "fake_kal_aus"
LOG = []
CALS = {"calendar.familie": ("Familie", 7), "calendar.arbeit": ("Arbeit", 7), "calendar.feiertage": ("Feiertage", 0), "calendar.paket_zustellung": ("Zustellung", 0)}


def welt():
    h = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    mo = h - timedelta(days=h.weekday())
    L = []

    def t(c, n, tag, von=None, bis=None, **k):
        d = mo + timedelta(days=tag)
        if von is None:
            a, z = {"date": d.date().isoformat()}, {"date": (d + timedelta(days=bis or 1)).date().isoformat()}
        else:
            a, z = ({"dateTime": (d + timedelta(hours=x)).astimezone().isoformat()} for x in (von, bis))
        L.append({"cal": c, "summary": n, "start": a, "end": z, "uid": k.pop("uid", uuid.uuid4().hex), **k})
    F, A = "calendar.familie", "calendar.arbeit"
    t(F, "Urlaub", 4, None, 5, location="Am Meer")
    t(F, "Zahnarzt", 1, 9, 9.75, location="Hauptstraße 1", description="Karte mitnehmen\nhttps://example.com/termin", uid="zahn")
    t(F, "Fußball", 2, 17, 18.5)
    t(F, "Abendessen bei Anna", 3, 19, 22)
    t(A, "Besprechung", 0, 10, 11.5)
    t(A, "Telefonat", 0, 10.5, 11)
    t(A, "Planung", 0, 10.75, 12)
    t(A, "Übergabe", 3, 14, 15)
    t("calendar.feiertage", "Feiertag", 9)
    t("calendar.paket_zustellung", "Paket kommt", 2, 12, 14)
    for w in range(-6, 30):
        t(A, "Wochenstart", w * 7, 8, 8.5, uid="serie", recurrence_id=(mo + timedelta(days=w * 7, hours=8)).strftime("%Y%m%dT%H%M%S"), rrule="FREQ=WEEKLY")
    for i in range(7):
        t(F, f"Aufgabe {i + 1}", 15, 8 + i, 9 + i)
    return L


def faelsche(K):
    L = welt()

    def da():
        if AUS.exists():
            raise aiohttp.ClientError("weg")

    async def hole(self, s, pfad, **p):
        da()
        if pfad == "calendars":
            return [{"entity_id": c, "name": n} for c, (n, _) in CALS.items()]
        if pfad.startswith("states/"):
            return {"attributes": {"supported_features": CALS[pfad[7:]][1]}}
        a, z = (datetime.fromisoformat(p[k].replace("Z", "+00:00")) for k in ("start", "end"))
        w = lambda x: datetime.fromisoformat(x.get("date") or x["dateTime"]).astimezone()  # noqa: E731
        return [{k: v for k, v in e.items() if k != "cal"} for e in L if e["cal"] == pfad[10:] and w(e["start"]) < z and w(e["end"]) > a]

    async def sende(self, s, typ, **d):
        try:
            da()
        except aiohttp.ClientError:
            raise ValueError("Dein Server ist gerade nicht erreichbar") from None
        LOG.append([typ, d])
        if typ.endswith(("delete", "update")):
            r, ab = d.get("recurrence_id"), "recurrence_range" in d
            L[:] = [e for e in L if not (e["cal"] == d["entity_id"] and e["uid"] == d["uid"] and (not r or e.get("recurrence_id") == r or ab and e["recurrence_id"] >= r))]
        if typ.endswith(("create", "update")):
            e = d["event"]
            k = "date" if len(e["dtstart"]) == 10 else "dateTime"
            L.append({"cal": d["entity_id"], "summary": e["summary"], "start": {k: e["dtstart"]}, "end": {k: e["dtend"]}, "uid": d.get("uid") or uuid.uuid4().hex, "description": e.get("description"), "location": e.get("location"), "rrule": e.get("rrule")})
    K.hole, K.sende, K.netz = hole, sende, lambda self, q: {"refresh": "x"}
    return L
