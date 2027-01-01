"""Nachgestelltes Paperless für fake_server.py. Alle Dokumente sind erfunden."""
import io
import time

from PIL import Image, ImageDraw

T0 = 1798000000
TAG = {"Rechnung": "#e0554f", "Versicherung": "#4a90d9", "Haus": "#5fb36a", "Wichtig": "#ffd45c"}
WER = ["Stadtwerke", "Versicherung Nord", "Autohaus", "Finanzamt", "Zahnarztpraxis"]
DOCS = [{"id": i, "name": f"{('Rechnung', 'Vertrag', 'Bescheid', 'Angebot')[i % 4]} {WER[i % 5]} {i}.pdf", "wer": WER[i % 5], "art": ("Rechnung", "Vertrag", "Bescheid", "Angebot")[i % 4], "tags": [list(TAG)[i % 4]] + (["Wichtig"] if i % 7 == 0 else []), "t": T0 - i * 86400 * 11} for i in range(1, 61)]
LOG, HIST = [], []


def jahr(d): return time.strftime("%Y", time.gmtime(d["t"]))  # noqa: E704


GR = {"Korrespondenten": lambda d: [d["wer"]], "Dokumenttypen": lambda d: [d["art"]], "Tags": lambda d: d["tags"], "Jahre": lambda d: [jahr(d)]}


def zeile(d):
    return {"name": d["name"], "dir": False, "mtime": d["t"], "kind": "pdf", "doc": d["id"], "thumb": f"d:{d['id']}", "sub": time.strftime("%d.%m.%Y", time.gmtime(d["t"])) + " · " + d["wer"], "tags": [{"n": t, "c": TAG[t], "t": "#fff"} for t in d["tags"]]}


def gruppe(g):
    n = {}
    for d in DOCS:
        for v in GR[g](d):
            n[v] = n.get(v, 0) + 1
    return [{"name": k, "dir": True, "count": n[k]} for k in sorted(n)]


def seite(d):
    im = Image.new("RGB", (620, 877), "white")
    z = ImageDraw.Draw(im)
    z.text((60, 60), d["wer"], fill="#246", font_size=30)
    z.text((60, 190), d["art"], fill="#111", font_size=36)
    for i in range(17):
        z.rectangle([60, 270 + i * 30, 560 - (i * 97 % 190), 280 + i * 30], fill="#c9ced6")
    return im


def antwort(h, method, pfad, sub, q, b, neu):
    """Wahr, wenn die Anfrage Paperless galt"""
    if pfad == "/api/paperless/history":
        jetzt = time.time()
        fertig = [x for x in HIST if jetzt - x["t"] > 4]
        for x in fertig:
            if not x["da"]:
                x["da"] = True
                DOCS.insert(0, {"id": 100 + len(DOCS), "name": x["file"].rsplit(".", 1)[0] + ".pdf", "wer": "Autohaus", "art": "Rechnung", "tags": ["Rechnung"], "t": int(jetzt)})
        r = lambda x, s: {"app": "Paperless", "what": "Eingelesen", "t": x["t"], "state": s, "name": x["file"].rsplit(".", 1)[0] if s == "ok" else x["file"], "file": x["file"], "text": "", "path": "Alle Dokumente/" + x["file"].rsplit(".", 1)[0] + ".pdf" if s == "ok" else None}  # noqa: E731
        h._json(200, {"now": [r(x, "run") for x in HIST if x not in fertig], "wait": [], "done": [r(x, "ok") for x in fertig] + [{"app": "Paperless-AI", "what": "Titel und Tags vergeben", "t": T0, "state": "ok", "name": DOCS[3]["name"][:-4], "path": "Alle Dokumente/" + DOCS[3]["name"], "text": "Rechnung, Haus"}, {"app": "Paperless", "what": "Einlesen", "t": T0 - 900, "state": "fail", "name": "kaputt.pdf", "text": "Schon vorhanden (Dokument 12)"}], "warn": []})
        return True
    if pfad == "/api/paperless/reread":
        LOG.append(b)
        h._json(200, {"ok": True, "msg": f"{len(b['docs'])} Dokumente in der Warteschlange von Paperless"})
        return True
    if (q.get("root") or b.get("root")) != "paperless":
        return False
    p = q.get("path", "").split("/")
    if sub == "list":
        if p == [""]:
            l = [{"name": n, "dir": True, "count": c} for n, c in (("Alle Dokumente", len(DOCS)), ("Posteingang", 3), ("Neu hinzugefügt", len(DOCS)), *((g, len(gruppe(g))) for g in GR), ("Scanverlauf", 0))]
        elif len(p) == 1:
            l = gruppe(p[0]) if p[0] in GR else [zeile(d) for d in (DOCS[:3] if p[0] == "Posteingang" else DOCS)]
        else:
            l = [zeile(d) for d in DOCS if p[1] in GR[p[0]](d)]
        h._json(200, {"items": l})
    elif sub == "search":
        w = q["q"].lower()
        h._json(200, {"results": [{**x, "path": f"{g}/{x['name']}", "sub": g} for g in ("Korrespondenten", "Dokumenttypen", "Tags") for x in gruppe(g) if w in x["name"].lower()] + [{**zeile(d), "path": "Alle Dokumente/" + d["name"], "snippet": f"Sehr geehrter Herr Beispiel, anbei die [[{q['q']}]] vom letzten Monat"} for d in DOCS if w in d["name"].lower()]})
    elif sub in ("thumb", "raw"):
        d = next((d for d in DOCS if d["name"] == p[-1]), DOCS[0])
        o = io.BytesIO()
        seite(d).save(o, "JPEG" if sub == "thumb" else "PDF")
        t = o.getvalue()
        h.send_response(200)
        h.send_header("Content-Type", "image/jpeg" if sub == "thumb" else "application/pdf")
        h.send_header("Content-Length", str(len(t)))
        h.end_headers()
        h.wfile.write(t)
    elif sub == "upload":
        n = len(h.rfile.read(int(h.headers.get("Content-Length") or 0)))
        off = int(q.get("offset") or 0) + n
        fertig = off >= int(q.get("total") or 0)
        if fertig:
            HIST.append({"file": q["name"], "t": time.time(), "da": False})
            LOG.append({"hoch": q["name"], "path": q.get("path", "")})
        h._json(200, {"done": fertig, "offset": off, "name": q["name"]})
    else:
        return False
    return True
