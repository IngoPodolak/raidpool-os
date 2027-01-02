"""Nachgestelltes Immich und Plex für fake_server.py. Alle Bilder sind gemalt, alle Titel erfunden."""
import io
import math
import os
import random
import time
from pathlib import Path

from PIL import Image, ImageDraw

LOG, FAV, WEG, STAND = [], {"foto-0003", "foto-0010"}, set(), {}
LINK = {"known": True, "linked": True}
ORTE = {"Alben": ["Urlaub 2026", "Garten", "Geburtstag", "Wanderungen", "Hausbau"], "Personen": ["Anna", "Max", "Unbenannt"], "Orte": ["Italien", "Norwegen"]}
T0 = 1798000000


def kn(i): return f"foto-{i:04d}"  # noqa: E704


def male(seed, w=900, h=600, text=""):
    r = random.Random(seed)
    im = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(im)
    a, z = [(r.randint(30, 120), r.randint(90, 180), r.randint(150, 240)), (r.randint(200, 250), r.randint(140, 210), r.randint(90, 190))][::r.choice((1, -1))]
    for y in range(h):
        t = y / h
        d.line([(0, y), (w, y)], fill=tuple(int(a[i] + (z[i] - a[i]) * t) for i in range(3)))
    d.ellipse([w * .6, h * .12, w * .6 + h * .18, h * .3], fill=(255, 244, 214))
    for k in range(3):
        c = tuple(int(v * (.62 - k * .17)) for v in (r.randint(60, 130), r.randint(100, 170), r.randint(100, 160)))
        o = h * (.5 + k * .15)
        d.polygon([(0, h)] + [(x, o + h * .09 * math.sin(x / (70 + 40 * k) + seed) + h * .05 * math.sin(x / 31 + seed * 2)) for x in range(0, w + 9, 9)] + [(w, h)], fill=c)
    if text:
        d.rectangle([0, h * .76, w, h], fill=(14, 16, 22))
        d.text((w / 2, h * .87), text, anchor="mm", fill="white", font_size=int(w / max(8, len(text) * .62)))
    return im


def jpg(im):
    b = io.BytesIO()
    im.save(b, "JPEG", quality=86)
    return b.getvalue()


def gesicht(seed):
    im = male(seed, 320, 320)
    d = ImageDraw.Draw(im)
    d.ellipse([50, 210, 270, 430], fill=(60 + seed * 40 % 150, 80, 120))
    d.ellipse([95, 60, 225, 220], fill=(228, 186, 150))
    return im


def asset(i):
    return {"name": f"DJI_{i:04d}.{'MP4' if i % 11 == 7 else 'JPG'}", "kind": "video" if i % 11 == 7 else "image", "size": 2_000_000 + i, "taken": T0 - i * 86400 * 9, "mtime": T0 - i * 86400 * 9, "w": 900, "h": 600, "camera": "Testkamera", "imm": kn(i), "fav": kn(i) in FAV, "duration": 42 if i % 11 == 7 else None,
            "src": {"root": "pool:p1", "path": f"Fotos/Immich/DJI_{i:04d}.JPG"} if i % 5 else None}


def alle():
    return [x for x in map(asset, range(120)) if x["imm"] not in WEG]


def jahr(x):
    return str(time.gmtime(x["taken"]).tm_year)


def liste(pfad):
    t = [p for p in pfad.split("/") if p]
    l = alle()
    if t[0] == "Zeitachse":
        if len(t) == 2:
            return [x for x in l if jahr(x) == t[1]]
        return [{"name": j, "dir": True, "count": len(v := [x for x in l if jahr(x) == j]), "cover": v[0]["imm"], "mtime": v[0]["taken"]} for j in sorted({jahr(x) for x in l}, reverse=True)]
    if t[0] == "Suche":
        return l[3:14]
    if len(t) == 1 and t[0] in ORTE:
        return [{"name": n, "dir": True, **({"cover": kn(i * 7 + 2), "count": 11 + i * 9, "sub": str(2026 - i)} if t[0] == "Alben" else {"face": f"gesicht{i:02d}", "named": n != "Unbenannt"} if t[0] == "Personen" else {})} for i, n in enumerate(ORTE[t[0]])]
    if t[0] == "Orte" and len(t) == 2:
        return [{"name": n, "dir": True} for n in ("Oberdorf", "Seestadt")]
    return l[2:2 + 7 * (1 + len(t[1]) % 4)]


# ---------- Plex
GENRES = ["Abenteuer", "Komödie", "Krimi", "Natur"]
FILME = ["Der lange Weg", "Nordlicht", "Hafenstadt", "Kein Zurück", "Blaue Stunde", "Ankerplatz", "Zwölf Türen", "Gipfelsturm", "Leise Töne", "Roter Sand", "Übermorgen", "Mondfähre", "Winterreise", "Echo", "Fernweh", "Gezeiten", "Irrlicht", "Jahresringe"]


def film(i):
    rk = f"1{i:02d}"
    return {"rk": rk, "kind": "movie", "t": FILME[i], "y": 2026 - i, "sec": "1", "th": f"/p/{rk}", "art": f"/a/{rk}", "dur": 30, "off": STAND.get(rk, 12 if i == 1 else 0), "seen": STAND.get(rk + "s", i % 4 == 3), "stars": 7.5, "added": T0 - i}


def folge(s, st, e):
    rk = f"3{s}{st}{e}"
    return {"rk": rk, "kind": "episode", "t": f"Kapitel {e}", "show": ["Küstenwache", "Stadtgeflüster"][s], "showrk": f"2{s}", "s": st, "e": e, "sec": "2", "th": f"/p/2{s}", "art": f"/a/2{s}", "still": f"/s/{rk}", "text": "Am Hafen geht ein altes Boot verloren, und niemand will etwas gesehen haben.", "dur": 30, "off": STAND.get(rk, 0), "seen": STAND.get(rk + "s", e == 1), "date": "2026-03-01"}


def serie(s):
    return {"rk": f"2{s}", "kind": "show", "t": ["Küstenwache", "Stadtgeflüster"][s], "y": 2024, "sec": "2", "th": f"/p/2{s}", "art": f"/a/2{s}", "n": 6, "left": 4, "kids": 2, "seen": False}


def staffel(s, st):
    return {"rk": f"2{s}{st}", "kind": "season", "t": f"Staffel {st}", "show": serie(s)["t"], "showrk": f"2{s}", "s": st, "sec": "2", "th": f"/p/2{s}{st}", "n": 3, "left": 2, "seen": False}


def album(i): return {"rk": f"5{i}", "kind": "album", "t": f"Album {i + 1}", "by": "Die Erfundenen", "y": 2025, "sec": "3", "th": f"/c/5{i}"}  # noqa: E704


def lied(i, e): return {"rk": f"6{i}{e}", "kind": "track", "t": f"Lied {e}", "by": "Die Erfundenen", "e": e, "dur": 30, "sec": "3", "th": f"/c/5{i}"}  # noqa: E704


def titel(rk):
    if rk[0] == "1":
        return film(int(rk[1:]))
    if rk[0] == "3":
        return folge(*map(int, rk[1:]))
    if rk[0] == "2":
        return serie(int(rk[1])) if len(rk) == 2 else staffel(int(rk[1]), int(rk[2]))
    if rk == "40":
        return {"rk": "40", "kind": "artist", "t": "Die Erfundenen", "sec": "3", "th": "/c/40"}
    return album(int(rk[1])) if rk[0] == "5" else lied(int(rk[1]), int(rk[2])) if rk[0] == "6" else {"rk": rk, "kind": "collection", "t": "Am Meer", "n": 4, "th": "/p/104"}


def plex(was, q):
    f, s = [film(i) for i in range(len(FILME))], [serie(0), serie(1)]
    if was == "me":
        return LINK
    if was == "home":
        if not LINK["linked"]:
            return {"link": LINK}
        return {"sections": [{"k": "1", "t": "Filme", "kind": "movie"}, {"k": "2", "t": "Serien", "kind": "show"}, {"k": "3", "t": "Musik", "kind": "artist"}], "me": LINK, "edit": True,
                "rows": [{"t": "Weiterschauen", "deck": True, "items": [f[1], folge(0, 1, 2)]}, {"t": "Neu in Filme", "sec": "1", "items": f[:12]}, {"t": "Neu in Serien", "sec": "2", "items": s}, {"t": "Neu in Musik", "sec": "3", "items": [album(i) for i in range(4)]}]}
    if was == "edit":
        x = titel(q["rk"])
        return {"rk": q["rk"], "kind": x["kind"], "t": x["t"], "sec": "1", "fields": [{"k": "title", "t": "Titel", "v": x["t"], "lock": False}, {"k": "titleSort", "t": "Sortiertitel", "v": x["t"], "lock": False}, {"k": "originallyAvailableAt", "t": "Erschienen", "v": "2025-03-04", "lock": True}, {"k": "summary", "t": "Inhalt", "v": "Ein Boot und ein Sturm.", "lock": False}],
                "tags": [{"k": "genre", "t": "Genres", "v": GENRES[:2], "lock": False}, {"k": "label", "t": "Etiketten", "v": [], "lock": False}], "art": [["poster", "Plakat"], ["art", "Hintergrund"], ["logo", "Logo"]],
                "prefs": [{"k": "languageOverride", "t": "Sprache der Angaben", "s": "Gilt nur für diesen Titel", "v": "", "vals": [["", "Wie Mediathek"], ["de-DE", "Deutsch"]]}], "info": [["Hinzugefügt", 1798650300]], "files": [{"f": "/pool/Filme/Der Leuchtturm (2025)/leuchtturm.mkv", "size": 5_200_000_000}]}
    if was == "art":
        return {"items": [{"id": f"b{i}", "th": f"/{'p' if q['what'] == 'poster' else 'a'}/{10 + i}", "on": i == 0, "by": ["com.plexapp.agents.themoviedb", "upload", "fanarttv"][i % 3]} for i in range(9)]}
    if was == "where":
        return {"sets": [{"rk": "70", "t": "Am Meer", "n": 4, "th": "/p/104", "in": True}, {"rk": "71", "t": "Winterabende", "n": 9, "th": "/p/103", "in": False}], "lists": [{"rk": "80", "t": "Abend", "n": 3, "th": "/c/80", "in": False}]}
    if was == "visible":
        return {"recommended": True, "home": False, "shared": False}
    if was == "matches":
        return {"items": [{"id": f"plex://movie/{i:024x}", "t": t, "y": 2025 - i, "th": f"/p/10{i}", "text": "Ein Wärter hütet sein Licht und ein Geheimnis."} for i, t in enumerate(["Der Leuchtturm", "Leuchtturm im Nebel"])]}
    if was == "people":
        return {"users": [{"id": "u1", "name": "Max", "plex": "Konto des Servers"}, {"id": "u2", "name": "Anna", "plex": ""}], "home": [{"id": "1", "name": "Max", "pin": False, "own": True}, {"id": "2", "name": "Anna", "pin": True, "own": False}], "error": ""}
    if was == "imdb":
        return {"on": False, "busy": False, "error": "", "since": 0}
    if was == "person":
        return {"t": "Mara Beispiel", "text": "Erfundene Schauspielerin mit einer Vorliebe für Küsten.", "th": "/g/3", "born": "1980-05-04", "died": "", "place": "Beispielstadt", "groups": [{"t": "Schauspiel", "items": [{**f[0], "role": "Lotsin"}, {**f[3], "role": "Ärztin"}, {"kind": "movie", "t": "Verlorene Küste", "y": 2019, "th": "/p/105", "cid": "a" * 24, "role": "Kapitänin"}, {"kind": "show", "t": "Hafenlichter", "y": 2016, "th": "/p/107", "cid": "b" * 24, "role": "Gast"}]}]}
    if was == "title":
        return {"kind": "movie", "t": "Verlorene Küste", "y": 2019, "th": "/p/105", "art": "/a/105", "cid": q["cid"], "text": "Eine Kapitänin sucht ihren Heimathafen.", "tag": "", "age": "de/12", "dur": 6300, "studio": "Beispielfilm", "genres": ["Drama"], "directors": ["Ida Muster"], "imdb": {"id": "tt0000001", "note": 7.4, "votes": 12840}, "cast": [{"key": "c" * 24, "t": "Mara Beispiel", "role": "Kapitänin", "th": "/g/3"}]}
    if was == "browse":
        l = {"1": f, "2": s, "3": [{"rk": "40", "kind": "artist", "t": "Die Erfundenen", "sec": "3", "th": "/c/40"}]}[q["sec"]]
        if q["sec"] == "1" and q.get("left"):
            l = [x for x in l if not x["seen"]]
        if q.get("q"):
            l = [x for x in l if q["q"].lower() in x["t"].lower()]
        if q.get("sort") == "titleSort":
            l = sorted(l, key=lambda x: x["t"])
        a = int(q.get("start") or 0)
        return {"items": l[a:a + 120], "total": len(l), "start": a, "letters": [[c, next(i for i, x in enumerate(l) if x["t"][0] == c)] for c in sorted({x["t"][0] for x in l})] if q.get("sort") == "titleSort" else []}
    if was == "filters":
        return {"filters": [{"k": "genre", "t": "Genre", "vals": [[str(i), g] for i, g in enumerate(GENRES)]}, {"k": "year", "t": "Jahr", "vals": [["2026", "2026"], ["2025", "2025"]]}]}
    if was == "collections":
        return {"items": [titel("70")]}
    if was == "playlists":
        return {"items": [{"rk": "80", "kind": "playlist", "t": "Abend", "n": 3, "th": "/c/80"}]}
    if was == "children":
        rk = q["rk"]
        l = f[2:6] if rk[0] == "7" else f[:3] if rk[0] == "8" else [album(i) for i in range(4)] if rk[0] == "4" else [lied(int(rk[1]), e) for e in range(1, 6)] if rk[0] == "5" else [staffel(int(rk[1]), e) for e in (1, 2)] if len(rk) == 2 else [folge(int(rk[1]), int(rk[2]), e) for e in (1, 2, 3)]
        return {"items": l}
    if was == "search":
        w = q["q"].lower()
        return {"groups": [g for g in ({"k": "movie", "t": "Filme", "items": [x for x in f if w in x["t"].lower()]}, {"k": "show", "t": "Serien", "items": [x for x in s if w in x["t"].lower()]}) if g["items"]]}
    if was == "leaves":
        rk = q["rk"]
        return {"items": [folge(int(rk[1]), st, e) for st in ([int(rk[2])] if len(rk) > 2 else (1, 2)) for e in (1, 2, 3)]}
    if was == "item":
        x = titel(q["rk"])
        x = {**x, "text": "Ein Boot, ein Sturm und eine Entscheidung, die alles ändert. Zwei Geschwister suchen nach ihrem Vater und finden mehr, als sie wollten.", "genres": GENRES[:2], "tag": "Nichts bleibt, wie es war", "cast": [{"t": n, "role": "Rolle", "th": f"/g/{n}"} for n in ("Anna Beispiel", "Max Muster", "Lena Probe")], "marks": [["IMDb", "7.5"], ["Publikum", "82 %"]], "age": "12", "secname": "Filme", "like": f[6:12] if x["kind"] == "movie" else [], "media": []}
        if x["kind"] in ("movie", "episode", "track"):
            x["media"] = [{"parts": [{"root": "pool:p1", "path": "Medien/Filme/Lang.mp4", "size": 900000, "video": ["1080p (H.264)"], "audio": ["Deutsch (AAC Stereo)"], "subs": []}]}]
        if x["kind"] == "show":
            x.update(items=[staffel(int(x["rk"][1]), e) for e in (1, 2)], deck=folge(int(x["rk"][1]), 1, 2))
        if x["kind"] in ("artist", "album", "collection"):
            x["items"] = plex("children", q)["items"]
        if x["kind"] == "season":
            x["items"] = [folge(int(x["rk"][1]), x["s"], e) for e in (1, 2, 3)]
        if x["kind"] == "episode" and x["e"] < 3:
            x["after"] = folge(int(x["rk"][1]), x["s"], x["e"] + 1)
        return x
    raise ValueError("Unbekannte Abfrage")


def bild(key):
    k, n = key.strip("/").split("/", 1)
    seed = sum(map(ord, n)) * 7 + int("".join(c for c in n if c.isdigit()) or 0)
    if k == "p":
        t = titel(n)
        return male(seed, 400, 600, t.get("show") or t["t"])
    return gesicht(seed) if k == "g" else male(seed, 500, 500) if k == "c" else male(seed, 1600, 900)


def antwort(h, method, u, q, b, pool):
    """Gehört die Anfrage zu Immich oder Plex? Dann beantworten und True liefern."""
    p = u.path
    if p == "/api/fm/immthumb" or p == "/api/fm/libthumb" and not q["key"].startswith("p:") or p == "/api/fm/thumb" and q.get("root") == "immich":
        d = jpg(bild(q["key"][2:]) if "libthumb" in p else gesicht(int(q["person"][7:]) + 3) if q.get("person") else male(int((q.get("id") or "foto-5")[5:]), *((1500, 1000) if int(q.get("size") or 320) > 640 else (480, 320))))
        h.send_response(200)
        h.send_header("Content-Type", "image/jpeg")
        h.send_header("Content-Length", str(len(d)))
        h.end_headers()
        h.wfile.write(d)
        return True
    if p == "/api/fm/list" and q.get("root") == "immich":
        h._json(200, {"root": "immich", "items": liste(q["path"])})
    elif p == "/api/immich/fav":
        (FAV.add if b["on"] else FAV.discard)(b["id"])
        LOG.append(["fav", b["id"], b["on"]])
        h._json(200, {"ok": True})
    elif p == "/api/fm/delete" and b.get("root") == "immich":
        for x in b["paths"]:
            WEG.update(y["imm"] for y in liste(x.rsplit("/", 1)[0]) if y["name"] == x.rsplit("/", 1)[1])
        LOG.append(["weg", b["paths"]])
        h._json(200, {"ok": True})
    elif p == "/api/plex/act":
        LOG.append(["plex", b])
        if b["do"] == "link":
            LINK["linked"] = b["link"]["do"] == "own"
            return h._json(200, {"url": "https://plex.example.com/link", "code": "AB12", "qr": "<svg viewBox='0 0 10 10' xmlns='http://www.w3.org/2000/svg'><path d='M0 0h4v4h-4zM6 0h4v4h-4zM0 6h4v4h-4zM5 5h2v2h-2zM8 8h2v2h-2z'/></svg>"} if b["link"]["do"] == "start" else {"name": "max"} if b["link"]["do"] == "own" or len(LOG) > 2 else {"wait": True}) or True
        if b["do"] not in ("seen", "unseen", "progress"):
            return h._json(200, {"ok": True}) or True
        rk = str(b["rk"])
        STAND[rk], STAND[rk + "s"] = (int(b.get("at") or 0), False) if b["do"] == "progress" else (0, b["do"] == "seen")
        h._json(200, {"ok": True})
    elif p.startswith("/api/plex/"):
        h._json(200, plex(p.rsplit("/", 1)[1], q))
    elif p == "/test/log":
        h._json(200, {"log": LOG})
    else:
        return False
    return True


def dateien(pool):
    """Die Fotos, auf die Immich im Pool zeigt."""
    d = Path(pool) / "Fotos/Immich"
    d.mkdir(parents=True, exist_ok=True)
    for x in alle():
        if x["src"] and not os.path.exists(f := Path(pool) / x["src"]["path"]) and x["kind"] == "image":
            f.write_bytes(jpg(male(int(x["imm"][5:]))))

