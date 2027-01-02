"""Zusatzangaben für die Spalten im Dateimanager: Aufnahmedatum, Abmessungen, Länge und Kamera von Dateien auf diesem Gerät.
Gelesen wird nebenher, das Ergebnis bleibt im Speicher, bis sich die Datei ändert."""
import json
import os
import subprocess
import threading
import time
from concurrent.futures import ThreadPoolExecutor

from raidpool_linux import localfs

KENNT, OFFEN = {}, set()
LOCK = threading.Lock()
POOL = ThreadPoolExecutor(3, thread_name_prefix="merkmale")


def bild(p):
    from PIL import Image  # noqa: PLC0415
    with Image.open(p) as im:
        w, h = im.size
        e = im.getexif()
        if e.get(0x0112) in (5, 6, 7, 8):   # hochkant aufgenommen
            w, h = h, w
        sub = e.get_ifd(0x8769)
        t = sub.get(0x9003) or e.get(0x0132)
        out = {"w": w, "h": h, "camera": str(e.get(0x0110) or "").strip("\0 ") or None}
        if t:
            out["taken"] = int(time.mktime(time.strptime(str(t)[:19], "%Y:%m:%d %H:%M:%S")))
        return out


def genau(p, art):
    """Alles, was Kamera und Datei hergeben, für die Eigenschaften einer einzelnen Datei."""
    if art == "image":
        from PIL import Image  # noqa: PLC0415
        out = bild(p)
        with Image.open(p) as im:
            s = im.getexif().get_ifd(0x8769)

        def zahl(k):
            try:
                return float(s[k])
            except (KeyError, TypeError, ValueError, ZeroDivisionError):
                return 0
        t = zahl(0x829A)
        out.update(lens=str(s.get(0xA434) or "").strip("\0 "), fnum=round(zahl(0x829D), 1), iso=s.get(0x8827) if isinstance(s.get(0x8827), int) else 0,
                   focal=f"{zahl(0x920A):g} mm" if zahl(0x920A) else "", exposure=f"1/{round(1 / t)} s" if 0 < t < .5 else f"{t:g} s" if t else "")
        return {k: v for k, v in out.items() if v}
    if art not in ("video", "audio"):
        return {}
    out = film(p)
    out["duration"] = out.pop("dur", None)
    r = subprocess.run(["ffprobe", "-v", "quiet", "-of", "json", "-show_entries", "format=bit_rate:stream=codec_name,codec_type,avg_frame_rate", p], capture_output=True, text=True, timeout=20, check=False)
    j = json.loads(r.stdout or "{}")
    v = next((x for x in j.get("streams", []) if x.get("codec_type") == "video"), {})
    a, _, b = str(v.get("avg_frame_rate") or "").partition("/")
    out.update(codec=" + ".join(dict.fromkeys(str(x.get("codec_name") or "").upper() for x in j.get("streams", []) if x.get("codec_type") in ("video", "audio"))),
               fps=round(int(a) / int(b), 2) if a.isdigit() and b.isdigit() and int(b) else 0, bitrate=int(j.get("format", {}).get("bit_rate") or 0))
    return {k: v for k, v in out.items() if v}


def film(p):
    r = subprocess.run(["ffprobe", "-v", "quiet", "-of", "json", "-show_entries", "format=duration:format_tags=creation_time:stream=width,height,codec_type", p], capture_output=True, text=True, timeout=20, check=False)
    j = json.loads(r.stdout or "{}")
    v = next((s for s in j.get("streams", []) if s.get("codec_type") == "video"), {})
    return {"dur": float(j.get("format", {}).get("duration") or 0) or None, "w": v.get("width"), "h": v.get("height")}


def lesen(key, p, art, fertig):
    try:
        d = bild(p) if art == "image" else film(p)
    except Exception:  # noqa: BLE001  – eine kaputte Datei hat eben keine Angaben
        d = {}
    with LOCK:
        if len(KENNT) > 40000:
            KENNT.clear()
        KENNT[key] = {k: v for k, v in d.items() if v}
        OFFEN.discard(key)
        leer = not OFFEN
    if leer:
        fertig()


def von(dateien, fertig=lambda: None):
    """dateien: [(Name, echter Pfad)] → ({Name: Angaben}, wie viele noch fehlen)"""
    out, neu = {}, []
    for name, p in dateien[:5000]:
        art = localfs.kind_of(name)
        if art not in ("image", "video", "audio"):
            continue
        try:
            st = os.stat(p)
        except OSError:
            continue
        key = (p, st.st_size, int(st.st_mtime))
        with LOCK:
            if key in KENNT:
                out[name] = KENNT[key]
                continue
            if key not in OFFEN:
                OFFEN.add(key)
                neu.append((key, p, art))
            out.setdefault("", 0)
    fehlt = out.pop("", None) is not None
    for x in neu:
        POOL.submit(lesen, *x, fertig)
    return out, fehlt
