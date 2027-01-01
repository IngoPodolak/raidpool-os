"""Fotos und Medien: was auf dem Laptop liegt und was Immich und Plex auf dem Server haben, in einer Liste.
Alles Gelesene bleibt auf dem Laptop liegen. Die Fenster sind damit sofort da und zeigen auch unterwegs noch, was es gibt."""
import base64
import hashlib
import io
import json
import os
import re
import threading
import time
import urllib.parse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from raidpool_linux import localfs
from raidpool_linux.conn import save_json

import merkmale

ABLAGE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "raidpool-os"
MERK = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "raidpool-os/medien.json"
BILDER, PLATZ = ABLAGE / "bilder", 2_000_000_000
TOP = ("Alben", "Personen", "Orte")


PFLEGE = ("save", "art", "add", "take", "drop", "visible", "match", "refresh", "scan", "imdb", "korb")


def verkleinert(pfad):
    """Eigenes Bild für Plex: höchstens 2160 Punkte, durchsichtige Logos bleiben PNG."""
    from PIL import Image, ImageOps
    try:
        with Image.open(pfad) as b:
            b = ImageOps.exif_transpose(b)
            b.thumbnail((2160, 2160))
            klar, aus = b.mode in ("RGBA", "LA", "P"), io.BytesIO()
            b.convert("RGBA" if klar else "RGB").save(aus, "PNG" if klar else "JPEG", **({} if klar else {"quality": 92}))
    except (OSError, ValueError):
        raise ValueError("Das ist kein Bild, das sich lesen lässt") from None
    return base64.b64encode(aus.getvalue()).decode()


def schreib(f, d):
    f.parent.mkdir(parents=True, exist_ok=True)
    t = f.with_suffix(f".{threading.get_ident()}.tmp")
    t.write_text(json.dumps(d, ensure_ascii=False, separators=(",", ":")))
    t.replace(f)


def lies(f, sonst=None):
    try:
        return json.loads(f.read_text())
    except (OSError, ValueError):
        return sonst


def kurz(x, pfad):
    """Ein Foto aus Immich. Liegt die Datei im Pool, zählt dieser Ort: Er bleibt gleich und funktioniert auch offline."""
    s = x.get("src") or {}
    return {"name": x["name"], "size": x.get("size"), "mtime": x.get("taken") or x.get("mtime") or 0, "taken": x.get("taken") or 0, "kind": x.get("kind"), "imm": x.get("imm"), "fav": bool(x.get("fav")),
            "w": x.get("w"), "h": x.get("h"), "camera": x.get("camera"), "root": s.get("root") or "immich", "path": s.get("path") or f"{pfad}/{x['name']}", "immpfad": f"{pfad}/{x['name']}"}


class Medien:
    def __init__(self, app, bump):
        self.A, self.S, self.bump = app, app.server, bump
        self.jahre, self.holt, self.at, self.lock, self.fehler = None, False, 0, threading.Lock(), ""
        self.stand, self.neu, self.holen = 0, {}, set()
        self.pool, self.aufraeumen = ThreadPoolExecutor(4, thread_name_prefix="medien"), 0

    # ------------------------------------------------------------ Fotos
    def _fm(self, pfad, timeout=90):
        return self.S.json("GET", "/api/fm/list?" + urllib.parse.urlencode({"root": "immich", "path": pfad}), timeout=timeout).get("items") or []

    def _zeit(self):
        """Zeitachse nachführen: nur die Jahre, in denen sich etwas geändert hat. Alle halbe Stunde einmal alles, wegen der Favoriten."""
        try:
            da = self._fm("Zeitachse")
            alt, ganz = self.jahre["jahre"], time.time() - self.jahre.get("ganz", 0) > 1800
            neu = {x["name"]: [x.get("count") or 0, int(x.get("mtime") or 0)] for x in da}
            weg = [j for j in neu if ganz or alt.get(j, {}).get("k") != neu[j]]
            fertig = False
            for j, l in zip(weg, self.pool.map(lambda j: self._fm("Zeitachse/" + j, 300), weg)):
                d = {"k": neu[j], "l": [kurz(x, "Zeitachse/" + j) for x in l]}
                if alt.get(j) != d:
                    fertig, alt[j] = True, d
            for j in [j for j in alt if j not in neu]:
                del alt[j]
                fertig = True
            self.fehler = ""
            if ganz:
                self.jahre["ganz"] = time.time()
            if fertig or ganz:
                schreib(ABLAGE / "fotos.json", self.jahre)
            if fertig:
                self.stand += 1
                self.bump(True)
        except (ValueError, ConnectionError) as e:
            s, self.fehler = self.fehler, str(e)
            if s != self.fehler:
                self.bump(True)
        finally:
            self.at, self.holt = time.time(), False

    def _immich(self):
        with self.lock:
            if self.jahre is None:
                self.jahre = lies(ABLAGE / "fotos.json") or {"jahre": {}, "ganz": 0}
            if not self.holt and time.time() - self.at > 45 and self.S.resolve():
                self.holt = True
                threading.Thread(target=self._zeit, daemon=True).start()
        return [x for j in list(self.jahre["jahre"].values()) for x in j["l"]]

    def liste(self, pfad, stand=""):
        """Wie fotos(), aber ohne die ganze Liste, wenn sich seit dem letzten Mal nichts geändert hat."""
        d = self.fotos(pfad)
        off = {(x["root"], x["path"]) for x in self.A.off.items}
        s = hashlib.sha1(repr((pfad, self.stand, d["pending"], d.get("fehler"), d.get("laedt"), sorted(off), len(d["items"]), [(x["path"], x["mtime"], x.get("taken"), x.get("w")) for x in d["items"] if x.get("echt")])).encode()).hexdigest()[:16]
        if s == stand:
            return {"gleich": True, "pending": d["pending"]}
        for x in d["items"]:
            if (x["root"], x["path"]) in off and not x.get("dev"):
                x["dev"] = "da"
        return {**d, "stand": s}

    def _laptop(self, root="local:pictures", arten="image,video"):
        try:
            d = localfs.media(root, "", True, arten)
            top = localfs.resolve(root, "")[1]
        except (ValueError, OSError):
            return [], 0
        m, fehlt = merkmale.von([(x["path"], os.path.join(top, x["path"])) for x in d["items"]], self.bump)
        for x in d["items"]:
            x.update({("duration" if k == "dur" else k): v for k, v in m.get(x["path"], {}).items()}, root=root, dev="da", echt=os.path.join(top, x["path"]))
        return d["items"], int(fehlt)

    def fotos(self, pfad):
        """pfad: alle, Favoriten, Videos, laptop, filme, musik oder ein Ort in Immich wie „Alben/Urlaub 2026“."""
        if pfad in ("filme", "musik"):
            l, fehlt = self._laptop(*(("local:videos", "video") if pfad == "filme" else ("local:music", "audio")))
            return {"items": l, "pending": fehlt}
        if pfad.split("/")[0] in (*TOP, "Suche"):
            return {"items": self._ort(pfad), "pending": 0}
        hier, fehlt = self._laptop()
        if pfad == "laptop":
            return {"items": hier, "pending": fehlt}
        fern = self._immich()
        # Dasselbe Foto auf Laptop und Server steht nur einmal da. Der Laptop liefert die Datei, Immich die Angaben
        da = {(x["name"].lower(), x["size"]): x for x in hier}
        l = []
        for x in fern:
            h = da.pop((x["name"].lower(), x["size"]), None)
            l.append({**x, "dev": "da", "echt": h["echt"], "hier": h["path"]} if h else x)
        l += da.values()
        if pfad == "Favoriten":
            l = [x for x in l if x.get("fav")]
        elif pfad == "Videos":
            l = [x for x in l if x["kind"] == "video"]
        return {"items": l, "pending": fehlt, "laedt": self.holt and not fern, "fehler": self.fehler if not fern else ""}

    def _merk(self, art, schluessel, hole):
        """Vom Server holen und behalten. Ohne Server kommt, was zuletzt da war."""
        f = ABLAGE / art / (hashlib.sha1(schluessel.encode()).hexdigest() + ".json")
        try:
            d = hole()
            schreib(f, d)
            return d, False
        except ConnectionError:
            d = lies(f)
            if d is None:
                raise ConnectionError("Keine Verbindung zum Server") from None
            return d, True

    def _bald(self, pfad, hole):
        """Sofort der letzte Stand, und wenn der älter als eine Minute ist, nebenher ein neuer."""
        f = ABLAGE / "fotos" / (hashlib.sha1(pfad.encode()).hexdigest() + ".json")
        d = self.neu[pfad][1] if pfad in self.neu else lies(f)
        if d is None:
            d = hole()
            self.neu[pfad] = (time.time(), d)
            schreib(f, d)
        elif time.time() - self.neu.get(pfad, (0,))[0] > 60 and pfad not in self.holen and self.S.resolve():
            self.holen.add(pfad)

            def los():
                try:
                    n = hole()
                    self.neu[pfad] = (time.time(), n)
                    if n != d:
                        schreib(f, n)
                        self.stand += 1
                        self.bump(True)
                except (ValueError, ConnectionError):
                    self.neu[pfad] = (time.time(), d)
                finally:
                    self.holen.discard(pfad)
            self.pool.submit(los)
        return d

    def _ort(self, pfad):
        return self._bald(pfad, lambda: [kurz(x, pfad) for x in self._fm(pfad)])

    def alben(self, pfad):
        """Alben, Personen oder Orte mit Titelbild."""
        if pfad.split("/")[0] not in TOP:
            raise ValueError("Diese Liste gibt es nicht")
        return {"items": self._bald("liste:" + pfad, lambda: [{"name": x["name"], "n": x.get("count"), "sub": x.get("sub") or "", "bild": x.get("cover") or "", "gesicht": x.get("face") or "", "zeit": x.get("mtime") or 0, "benannt": x.get("named", True)} for x in self._fm(pfad)])}

    def herz(self, b):
        r = self.S.json("POST", "/api/immich/fav", {"id": b["id"], "on": bool(b["an"])})
        for j in (self.jahre or {}).get("jahre", {}).values():
            for x in j["l"]:
                if x["imm"] == b["id"]:
                    x["fav"] = bool(b["an"])
        for _, l in self.neu.values():
            for x in l:
                if x.get("imm") == b["id"]:
                    x["fav"] = bool(b["an"])
        self.stand += 1
        self.bump(True)
        return r

    def loeschen(self, b):
        """In den Papierkorb: auf dem Laptop in den des Systems, auf dem Server in den von Immich. nur="laptop" lässt den Server in Ruhe."""
        fern = [x for x in b["items"] if x.get("imm") and b.get("nur") != "laptop"]
        hier = {}
        for x in b["items"]:
            if x.get("hier") or str(x["root"]).startswith("local:"):
                hier.setdefault("local:pictures" if x.get("hier") else x["root"], []).append(x.get("hier") or x["path"])
        # Die Namen in Immich sind nur in ihrer Liste eindeutig und können sich verschieben. Deshalb zählt die Kennung, der Name wird frisch nachgesehen
        orte, weg = {}, []
        for x in fern:
            orte.setdefault(x["immpfad"].rsplit("/", 1)[0], set()).add(x["imm"])
        for o, ids in orte.items():
            da = {y["imm"]: y["name"] for y in self._fm(o, 300)}
            weg += [(i, f"{o}/{da[i]}") for i in ids if i in da]
        if weg:
            self.S.json("POST", "/api/fm/delete", {"root": "immich", "paths": [p for _, p in weg]})
            self._raus([i for i, _ in weg])
        for root, l in hier.items():
            localfs.delete(root, l, False)
        self.stand += 1
        self.bump(True)
        return {"ok": True, "fehlt": len(fern) - len(weg)}

    def _raus(self, ids):
        """Gelöschtes sofort aus der eigenen Liste nehmen, der Abgleich bestätigt es später."""
        ids = set(ids)
        for k, (t, l) in list(self.neu.items()):
            if not k.startswith("liste:"):
                self.neu[k] = (t, [x for x in l if x.get("imm") not in ids])
        for j in (self.jahre or {}).get("jahre", {}).values():
            j["l"] = [x for x in j["l"] if x["imm"] not in ids]
            j["k"] = None
        self.at = 0

    # ------------------------------------------------------------ Bilder
    def bild(self, q):
        """Vorschaubild als Datei auf dem Laptop. Was vom Server kam, bleibt liegen."""
        art, g = q.get("art"), int(q.get("size") or 320)
        g = 1600 if g > 640 else 640 if g > 320 else 320
        if art == "datei" and localfs.is_local(q["root"]):
            return localfs.thumb(q["root"], q["path"], g)
        if art == "echt":   # Foto aus Immich, das auch auf dem Laptop liegt
            return localfs.thumb("local:pictures", q["path"], g)
        if art == "imm" and re.fullmatch(r"[\w-]{8,64}", q["id"]):
            w = "/api/fm/immthumb?" + urllib.parse.urlencode({"id": q["id"], "size": g})
        elif art == "person" and re.fullmatch(r"[\w-]{8,64}", q["id"]):
            w = "/api/fm/immthumb?" + urllib.parse.urlencode({"person": q["id"], "size": g})
        elif art == "plex":
            w = "/api/fm/libthumb?" + urllib.parse.urlencode({"root": "plex", "key": "i:" + q["key"], "size": 1920 if g == 1600 else g})
        elif art == "datei":
            w = "/api/fm/thumb?" + urllib.parse.urlencode({"root": q["root"], "path": q["path"], "size": g})
        else:
            raise ValueError("Kein Bild")
        h = hashlib.sha1((w + "|" + q.get("v", "")).encode()).hexdigest()
        f = BILDER / h[:2] / (h + ".jpg")
        if f.exists():
            if time.time() - f.stat().st_mtime > 86400:   # gebraucht: bleibt beim Aufräumen länger liegen
                os.utime(f)
            return str(f)
        r, c = self.S.request("GET", w, timeout=60)
        try:
            d = r.read()
        finally:
            c.close()
        if r.status >= 400 or len(d) < 100:
            raise ValueError("Kein Bild")
        f.parent.mkdir(parents=True, exist_ok=True)
        t = f.with_suffix(f".{threading.get_ident()}.tmp")
        t.write_bytes(d)
        t.replace(f)
        if time.time() - self.aufraeumen > 3600:
            self.aufraeumen = time.time()
            self.pool.submit(self._platz)
        return str(f)

    @staticmethod
    def _platz():
        l = sorted((s.st_mtime, s.st_size, p) for p in BILDER.glob("*/*.jpg") if (s := p.stat()))
        zu = sum(x[1] for x in l) - PLATZ
        for _, n, p in l:
            if zu <= 0:
                break
            p.unlink(missing_ok=True)
            zu -= n

    # ------------------------------------------------------------ Plex
    def plex(self, q):
        """Abfrage an Plex auf dem Server. schnell=1 liefert sofort den letzten Stand, falls es einen gibt."""
        q = dict(q)
        was, schnell = q.pop("was"), q.pop("schnell", "")
        q.pop("vk", None)
        if not re.fullmatch(r"[a-z]{2,12}", was):
            raise ValueError("Unbekannte Abfrage")
        w = was + "?" + urllib.parse.urlencode(sorted(q.items()))
        if schnell:
            return {**(lies(ABLAGE / "plex" / (hashlib.sha1(w.encode()).hexdigest() + ".json")) or {"leer": True}), "alt": True}
        d, alt = self._merk("plex", w, lambda: self.S.json("GET", "/api/plex/" + w))
        if was == "item":
            self._offen(d)
        if not alt:
            self.pool.submit(self._nachtragen)
        return {**d, "alt": alt}

    def _offen(self, x):
        """Wie weit man unterwegs gekommen ist, weiß Plex vielleicht noch nicht."""
        o = (lies(MERK) or {}).get("stand", {}).get(x.get("rk"))
        if o:
            x["off"] = 0 if o["do"] == "seen" else o["at"]
            x["seen"] = x.get("seen") or o["do"] == "seen"
        m = (lies(MERK) or {}).get("da", {}).get(x.get("rk"))
        x["da"] = bool(m)
        if m and os.path.isfile(f := self.A.off.local_of(m["root"], m["path"])) and os.path.getsize(f) >= (m["size"] or 1):
            x["echt"] = f

    def tu(self, b):
        """Gesehen, ungesehen oder die Stelle im Film. Ohne Verbindung wird es nachgetragen."""
        if b.get("do") in PFLEGE:
            return self._pflege(dict(b))
        if b.get("do") not in ("seen", "unseen", "progress", "link"):
            raise ValueError("Unbekannte Aktion")
        try:
            r = self.S.json("POST", "/api/plex/act", b, timeout=30)
        except ConnectionError:
            if b["do"] == "link":
                raise
            with self.lock:
                d = lies(MERK) or {}
                d.setdefault("stand", {})[str(b["rk"])] = {"do": b["do"], "at": int(b.get("at") or 0)}
                save_json(str(MERK), d)
            r = {"ok": True, "spaeter": True}
        x = (lies(MERK) or {}).get("da", {}).get(str(b.get("rk")))
        if x and b["do"] != "link":
            with self.lock:
                d = lies(MERK)
                d["da"][str(b["rk"])].update(off=int(b.get("at") or 0) if b["do"] == "progress" else 0, seen=b["do"] == "seen" or x.get("seen") and b["do"] != "unseen")
                save_json(str(MERK), d)
        return r

    def _pflege(self, b):
        """Angaben, Bilder, Sammlungen und Zuordnung. Das prüft und darf nur der Server, ohne Verbindung geht es nicht."""
        try:
            if b["do"] == "korb":
                return self._korb(str(b["rk"]))
            if datei := b.pop("datei", ""):
                b["data"] = verkleinert(datei)
            return self.S.json("POST", "/api/plex/act", b, timeout=120)
        except ConnectionError:
            raise ValueError("Dafür braucht es die Verbindung zum Server") from None

    def _korb(self, rk):
        """Die Dateien eines Films oder einer Folge in den Papierkorb des Pools."""
        x = self.S.json("GET", "/api/plex/item?" + urllib.parse.urlencode({"rk": rk}))
        if x.get("kind") not in ("movie", "episode"):
            raise ValueError("Das geht nur bei Filmen und Folgen")
        t = [p for m in x.get("media") or [] for p in m["parts"]]
        if not t or not all(p.get("path") and str(p.get("root")).startswith("pool:") for p in t):
            raise ValueError("Die Datei liegt nicht im Pool, lösche sie bitte in Plex")
        for root in {p["root"] for p in t}:
            self.S.json("POST", "/api/fm/delete", {"root": root, "paths": [p["path"] for p in t if p["root"] == root]}, timeout=120)
        try:
            self.S.json("POST", "/api/plex/act", {"do": "scan", "sec": x["sec"]}, timeout=30)
        except (ValueError, ConnectionError):
            pass   # Plex bemerkt es später von selbst
        return {"ok": True}

    def _nachtragen(self):
        with self.lock:
            d = lies(MERK) or {}
            for rk, o in list(d.get("stand", {}).items()):
                try:
                    self.S.json("POST", "/api/plex/act", {"rk": rk, **o, "end": 1}, timeout=20)
                except ConnectionError:
                    return
                except ValueError:
                    pass   # den Titel gibt es nicht mehr
                del d["stand"][rk]
                save_json(str(MERK), d)

    # ------------------------------------------------------------ Mitnehmen
    def mitnehmen(self, b):
        """Filme und Folgen auf den Laptop laden, samt Bildern und Angaben."""
        rk, d = str(b["rk"]), lies(MERK) or {}
        if not b.get("an"):
            x = d.get("da", {}).pop(rk, None)
            save_json(str(MERK), d)
            if x:
                self.A.host.handle({"cmd": "offline", "root": x["root"], "paths": [x["path"]], "on": False})
            self.bump(True)
            return {"ok": True}
        x = self.plex({"was": "item", "rk": rk})
        t = next((p for m in x.get("media") or [] for p in m["parts"]), {})
        if not t.get("path") or not t["root"].startswith("pool:"):
            raise ValueError("Die Datei liegt nicht im Pool, sie lässt sich nicht mitnehmen")
        with self.lock:
            d = lies(MERK) or {}
            d.setdefault("da", {})[rk] = {k: x.get(k) for k in ("rk", "kind", "t", "y", "th", "art", "still", "dur", "off", "seen", "text", "by", "show", "showrk", "s", "e", "sec")} | {"root": t["root"], "path": t["path"], "size": t.get("size") or 0}
            save_json(str(MERK), d)
        for k in {x.get("th"), x.get("art"), x.get("still")} - {None, ""}:
            self.pool.submit(self._sicher, {"art": "plex", "key": k, "size": 640})
        self.A.fresh(force=True)
        self.A.host.handle({"cmd": "offline", "root": t["root"], "paths": [t["path"]], "on": True, "pinned": True})
        self.bump(True)
        return {"ok": True}

    def _sicher(self, q):
        try:
            self.bild(q)
        except (ValueError, ConnectionError, OSError):
            pass

    def da(self):
        """Was mitgenommen ist, mit Ladestand."""
        l, laeuft = [], {j["name"]: j for j in self.A.all_jobs() if j["kind"] == "offline" and j["state"] in ("läuft", "wartet", "pausiert")}
        for x in (lies(MERK) or {}).get("da", {}).values():
            f = self.A.off.local_of(x["root"], x["path"])
            j = laeuft.get(x["path"].rsplit("/", 1)[-1])
            l.append({**x, "echt": f if os.path.isfile(f) and not j else "", "pct": int(100 * j["bytes"] / j["total"]) if j and j.get("total") else 0, "laedt": bool(j)})
        return {"items": l}

