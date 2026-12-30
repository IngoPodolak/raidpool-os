#!/usr/bin/python3
"""Anmelden mit dem Gesicht, nur mit Infrarot-Kameras wie bei Windows Hello. Bildschirme sind im Infrarotbild schwarz, ein Foto auf dem Handy genügt also nicht.
learn BENUTZER lernt ein Gesicht an, forget BENUTZER löscht es, auth ruft die Anmeldung auf (PAM), cams zeigt die Kameras.
Alles bleibt auf diesem Gerät. Gespeichert werden Merkmale des Gesichts als Zahlen, keine Bilder, lesbar nur für das System."""
import fcntl
import glob
import hashlib
import json
import os
import pwd
import re
import struct
import sys
import threading
import time
import urllib.request
from pathlib import Path

DIR, STATE, TRIES = Path("/var/lib/raidpool-os/face"), Path("/run/raidpool-face.json"), Path("/run/raidpool-face-tries.json")
ZOO = "https://media.githubusercontent.com/media/opencv/opencv_zoo/"
# OpenCV Zoo: YuNet (MIT) findet Gesichter, SFace (Apache 2.0) unterscheidet sie
FIND = ("c97242ce7f2a554e288b50eabd9f5df957e78801/models/face_detection_yunet/face_detection_yunet_2022mar.onnx", "50ef07f702a31741ca46a4c0d947773b64143b9362780237bf0d427d6c79bab7")
KNOW = ("ba91a3b91d00d76e86540d4013f944bd6b514e39/models/face_recognition_sface/face_recognition_sface_2021dec.onnx", "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79")
SAME, HITS = 0.50, 2        # strenger als die übliche Grenze von 0,36, dazu zwei verschiedene Bilder
LIMIT, WINDOW = 5, 600      # nach fünf Fehlversuchen in zehn Minuten nur noch mit Passwort
GREY = {b"GREY", b"Y8  ", b"Y10 ", b"Y12 ", b"Y16 ", b"Y8I ", b"L8  "}


def tell(state, text="", n=0):
    tmp = STATE.with_suffix(".neu")
    tmp.write_text(json.dumps({"state": state, "text": text, "pct": n, "at": int(time.time())}, ensure_ascii=False))
    tmp.chmod(0o644)
    tmp.replace(STATE)


def infrared(name, formats):
    return bool(formats) and (formats <= GREY or bool(re.search(r"\b(IR|infrared)\b", name, re.I)))


def cams():
    """Alle Kameras, die nur Graustufen liefern. Das sind die Infrarot-Kameras für Windows Hello, eingebaut oder angesteckt."""
    l = []
    for dev in sorted(glob.glob("/dev/video*"), key=lambda x: int(re.sub(r"\D", "", x) or 0)):
        try:
            fd = os.open(dev, os.O_RDWR | os.O_NONBLOCK)
        except OSError:
            continue
        try:
            cap = bytearray(104)
            fcntl.ioctl(fd, 0x80685600, cap)            # VIDIOC_QUERYCAP
            if not struct.unpack_from("<I", cap, 88)[0] & 1:   # keine Bilder, nur Zusatzdaten
                continue
            fm = set()
            for i in range(32):
                f = bytearray(64)
                struct.pack_into("<II", f, 0, i, 1)
                try:
                    fcntl.ioctl(fd, 0xC0405602, f)      # VIDIOC_ENUM_FMT
                except OSError:
                    break
                fm.add(bytes(f[44:48]))
            name = cap[16:48].split(b"\0")[0].decode(errors="replace")
            if infrared(name, fm):
                l.append({"dev": dev, "name": name})
        except OSError:
            continue
        finally:
            os.close(fd)
    return l


def model(m, load=False):
    f = DIR / m[0].rsplit("/", 1)[1]
    if not f.exists():
        if not load:
            raise FileNotFoundError(f)
        with urllib.request.urlopen(urllib.request.Request(ZOO + m[0], headers={"User-Agent": "RAIDPool-OS"}), timeout=60) as r:
            data = r.read()
        if hashlib.sha256(data).hexdigest() != m[1]:
            raise ValueError("Die Gesichtserkennung ließ sich nicht sauber laden")
        f.write_bytes(data)
    return str(f)


class Eye:
    def __init__(self, load=False):
        import cv2
        self.cv = cv2
        self.find = cv2.FaceDetectorYN.create(model(FIND, load), "", (320, 320), 0.8)
        self.know = cv2.FaceRecognizerSF.create(model(KNOW, load), "")

    def look(self, im):
        """Merkmale des größten Gesichts im Bild, oder nichts. Dunkle Bilder zwischen zwei Infrarot-Blitzen fallen weg."""
        cv = self.cv
        if im is None:
            return None
        if im.dtype != "uint8":
            im = cv.normalize(im, None, 0, 255, cv.NORM_MINMAX).astype("uint8")
        if im.ndim == 3:
            im = cv.cvtColor(im, cv.COLOR_BGR2GRAY) if im.shape[2] == 3 else im[:, :, 0]
        if im.mean() < 12:
            return None
        if max(im.shape) > 640:
            k = 640 / max(im.shape)
            im = cv.resize(im, None, fx=k, fy=k, interpolation=cv.INTER_AREA)
        im = cv.cvtColor(cv.createCLAHE(2.0, (8, 8)).apply(im), cv.COLOR_GRAY2BGR)
        self.find.setInputSize(im.shape[1::-1])
        f = self.find.detect(im)[1]
        if f is None:
            return None
        f = max(f, key=lambda x: x[2] * x[3])
        if f[2] < 70:   # zu weit weg für ein sicheres Ergebnis
            return None
        v = self.know.feature(self.know.alignCrop(im, f)).flatten()
        return [float(x) for x in v / ((v ** 2).sum() ** 0.5)]


def close(a, b):
    return sum(x * y for x, y in zip(a, b))


def frames(dev, until):
    """Bilder einer Kamera bis zum Zeitpunkt „until“. Eine Kamera, die klemmt, hält die anderen nicht auf."""
    import cv2
    c = cv2.VideoCapture(dev, cv2.CAP_V4L2)
    try:
        while c.isOpened() and time.monotonic() < until():
            ok, im = c.read()
            if ok:
                yield im
            else:
                time.sleep(0.05)
    finally:
        c.release()


def user_file(u):
    pwd.getpwnam(u)
    if not re.fullmatch(r"[a-z_][a-z0-9_-]*", u):
        raise ValueError("Unbekannter Benutzer")
    return DIR / f"{u}.json"


def learn(u):
    f = user_file(u)
    DIR.mkdir(parents=True, exist_ok=True)
    DIR.chmod(0o711)
    l = cams()
    if not l:
        return tell("bad", "Keine Infrarot-Kamera gefunden")
    tell("run", "Gesichtserkennung wird geladen", 5)
    Eye(True)
    have, need, end = {c["dev"]: [] for c in l}, 10, time.monotonic() + 40
    lock = threading.Lock()

    def work(c):
        eye, last = Eye(), 0
        for im in frames(c["dev"], lambda: end):
            v = eye.look(im)
            if v and time.monotonic() - last > 0.35:
                last = time.monotonic()
                with lock:
                    have[c["dev"]].append(v)
                    tell("run", "Schau in die Kamera und dreh den Kopf langsam ein wenig", 10 + int(85 * min(1, sum(len(x) for x in have.values()) / (need * len(l)))))
            if len(have[c["dev"]]) >= need:
                return
    tell("run", "Schau in die Kamera und dreh den Kopf langsam ein wenig", 10)
    ts = [threading.Thread(target=work, args=(c,), daemon=True) for c in l]
    for t in ts:
        t.start()
    for t in ts:
        t.join(max(0, end + 3 - time.monotonic()))
    good = {k: v for k, v in have.items() if len(v) >= 5}
    if not good:
        return tell("bad", "Es war kein Gesicht zu erkennen. Bitte näher herangehen und noch einmal versuchen")
    v = [x for y in good.values() for x in y]
    if min(max(close(a, b) for b in v if b is not a) for a in v) < 0.35:
        return tell("bad", "Es waren verschiedene Gesichter im Bild. Bitte allein noch einmal versuchen")
    fd = os.open(f.with_suffix(".neu"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        json.dump({"faces": v, "cams": [c["name"] for c in l if c["dev"] in good]}, fh)
    f.with_suffix(".neu").replace(f)
    n = len(good)
    return tell("done", "Dein Gesicht ist angelernt" + (f", mit {n} Kameras" if n > 1 else ""), 100)


def tries(add=None, clear=False):
    try:
        l = [t for t in json.loads(TRIES.read_text()) if time.time() - t < WINDOW]
    except (OSError, ValueError):
        l = []
    l = [] if clear else [*l, *([add] if add else [])]
    fd = os.open(TRIES, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:
        json.dump(l, fh)
    return len(l)


def auth():
    """0 heißt erkannt. In jedem anderen Fall fragt die Anmeldung wie immer nach dem Passwort."""
    e = os.environ
    if e.get("PAM_TYPE") != "auth" or e.get("PAM_SERVICE") != "gdm-password" or e.get("PAM_RHOST"):
        return 1
    try:
        faces = json.loads(user_file(e.get("PAM_USER", "")).read_text())["faces"]
    except (OSError, ValueError, KeyError):
        return 1
    l = cams()
    if not faces or not l or tries() >= LIMIT:
        return 1
    hit, end, seen = threading.Event(), time.monotonic() + 5, []

    def work(c):
        eye, n = Eye(), 0
        for im in frames(c["dev"], lambda: 0 if hit.is_set() else end):
            v = eye.look(im)
            if v:
                seen.append(1)
                n = n + 1 if max(close(v, x) for x in faces) >= SAME else 0
                if n >= HITS:
                    hit.set()
                    return
    ts = [threading.Thread(target=work, args=(c,), daemon=True) for c in l]
    for t in ts:
        t.start()
    while time.monotonic() < end and not hit.is_set() and any(t.is_alive() for t in ts):
        hit.wait(0.1)
    if hit.is_set():
        tries(clear=True)
        return 0
    if len(seen) >= HITS:   # ein fremdes Gesicht zählt, ein leerer Stuhl nicht
        tries(time.time())
    return 1


if __name__ == "__main__":
    a = sys.argv[1:]
    if a == ["auth"]:
        try:
            code = auth()
        except Exception:
            code = 1
        os._exit(code)
    elif a[:1] == ["learn"] and len(a) == 2:
        try:
            learn(a[1])
        except Exception as x:
            tell("bad", "Zum ersten Einrichten braucht der Laptop Internet" if isinstance(x, OSError) else str(x)[:200])
            raise
        os._exit(0)
    elif a[:1] == ["forget"] and len(a) == 2:
        user_file(a[1]).unlink(missing_ok=True)
        STATE.unlink(missing_ok=True)
    else:
        print(json.dumps(cams(), ensure_ascii=False))
