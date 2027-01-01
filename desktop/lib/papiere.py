"""Dokumente für das eigene Programm: Gescanntes aus Paperless und was auf dem Laptop zuletzt bearbeitet wurde.
Listen aus Paperless bleiben hier gespeichert und sind ohne Verbindung weiter da."""
import os
import shutil
import subprocess
import threading
import time
import urllib.parse
from pathlib import Path

import betrachter
from medien import ABLAGE, lies, schreib

MERK = ABLAGE / "papiere.json"
GRUPPEN = ("Korrespondenten", "Dokumenttypen", "Tags", "Jahre")
ALLE = "Alle Dokumente"
OFFICE = {*betrachter.TEXT, *betrachter.TAB, *betrachter.FOLIE, "pdf", "txt", "md", "csv"}
CRAFT = {"text": "wordcraft", "tabelle": "gridcraft", "folien": "deckcraft"}


def kurz(x):
    return {k: x[k] for k in ("name", "path", "dir", "count", "sub", "mtime", "kind", "doc", "tags", "snippet", "thumb") if x.get(k) is not None}


class Papiere:
    def __init__(self, server, orte):
        self.S, self.orte = server, orte
        self.lock, self.d = threading.Lock(), lies(MERK, {})

    def merke(self, k, v):
        with self.lock:
            alt = self.d.get(k)
            self.d[k] = {"t": time.time(), "v": v}
            for x in sorted(self.d, key=lambda x: -self.d[x]["t"])[300:]:
                del self.d[x]
            if not alt or alt["v"] != v:
                schreib(MERK, self.d)
        return v

    def hol(self, k, f, alt):
        """Frisch vom Server, sonst das Gemerkte. Gibt (Wert, ohne Verbindung)"""
        if alt:
            return (self.d.get(k) or {}).get("v"), False
        try:
            return self.merke(k, f()), False
        except (ConnectionError, OSError):
            if k not in self.d:
                raise ConnectionError from None
            return self.d[k]["v"], True

    def _ls(self, pfad):
        return [kurz(x) for x in self.S.json("GET", "/api/fm/list?" + urllib.parse.urlencode({"root": "paperless", "path": pfad}), timeout=60).get("items") or []]

    def frage(self, q):
        was, alt = q.get("was"), bool(q.get("alt"))
        if was == "wurzel":   # alles für das Menü auf einmal
            def f():
                return {"wurzel": self._ls(""), **{g: self._ls(g) for g in GRUPPEN}}
            v, off = self.hol("menue", f, alt)
            return {**(v or {}), "leer": v is None, "off": off}
        if was == "liste":
            v, off = self.hol("l:" + q["path"], lambda: self._ls(q["path"]), alt)
            return {"l": v or [], "leer": v is None, "off": off}
        if was == "suche":
            try:
                r = self.S.json("GET", "/api/fm/search?" + urllib.parse.urlencode({"root": "paperless", "path": "", "q": q["q"], "limit": 300}), timeout=60)
                return {"l": [kurz(x) for x in r.get("results") or []], "off": False}
            except (ConnectionError, OSError):
                w = q["q"].lower().split()
                l = (self.d.get("l:" + ALLE) or {}).get("v") or []
                return {"l": [{**x, "path": ALLE + "/" + x["name"]} for x in l if all(y in f"{x['name']} {x.get('sub', '')} {' '.join(t['n'] for t in x.get('tags') or [])}".lower() for y in w)], "off": True}
        if was == "verlauf":
            return self.S.json("GET", "/api/paperless/history", timeout=40)
        if was == "hier":
            return {"l": self.hier(), "neu": [k for k, v in CRAFT.items() if self.programm(v)]}
        raise ValueError("Das kennt der Dateidienst nicht")

    def hier(self, n=24):
        """Zuletzt geänderte Dokumente aus Dokumente, Schreibtisch und Downloads."""
        out, ab = [], time.time() - 400 * 86400
        for root, top in self.orte():
            t0 = time.monotonic()
            for d, unter, dateien in os.walk(top):
                tief = d[len(top):].count(os.sep)
                unter[:] = [] if tief >= 4 or time.monotonic() - t0 > 2 else [u for u in unter if not u.startswith(".") and u not in ("node_modules", "__pycache__")]
                for f in dateien:
                    if betrachter.ext(f) in OFFICE and not f.startswith((".", "~$")):
                        try:
                            s = os.stat(os.path.join(d, f))
                        except OSError:
                            continue
                        if s.st_mtime > ab:
                            out.append({"root": root, "path": os.path.relpath(os.path.join(d, f), top), "name": f, "zeit": int(s.st_mtime), "groesse": s.st_size})
        return sorted(out, key=lambda x: -x["zeit"])[:n]

    @staticmethod
    def programm(name):
        """Das Programm der ArtCraft-Suite, wenn es da ist."""
        for o in (Path.home() / ".local/share/applications", *(Path(p) / "applications" for p in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":"))):
            if f := next((f for f in o.glob("*.desktop") if name in f.name.lower() and "nightly" not in f.name.lower()), None):
                return str(f)
        return ""

    def tu(self, b):
        if b.get("neu"):
            f = self.programm(CRAFT[b["neu"]])
            if not f:
                raise ValueError("Das Programm dafür ist nicht installiert")
            subprocess.Popen([shutil.which("gio") or "gio", "launch", f], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return {"ok": True}
        if b.get("lesen") in ("ocr", "ai"):
            return self.S.json("POST", "/api/paperless/reread", {"mode": b["lesen"], "docs": [int(x) for x in b["docs"]][:300]}, timeout=60)
        raise ValueError("Das kennt der Dateidienst nicht")
