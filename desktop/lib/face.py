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
NV = b"NV12"   # Manche Kameras liefern ihr Infrarotbild im Farbformat ohne Farbe. Das gilt nur für geprüfte Modelle, sonst käme eine gewöhnliche Kamera durch
KNOWN = {"413c:c015"}   # Dell UltraSharp WB7022
GREY = {b"GREY", b"Y8  ", b"Y10 ", b"Y12 ", b"Y16 ", b"Y8I ", b"L8  "}


def tell(state, text="", n=0):
    tmp = STATE.with_suffix(".neu")
    tmp.write_text(json.dumps({"state": state, "text": text, "pct": n, "at": int(time.time())}, ensure_ascii=False))
    tmp.chmod(0o644)
    tmp.replace(STATE)


def infrared(name, formats, usb=""):
    return bool(formats) and ((usb in KNOWN and formats == {NV}) or formats <= GREY or bool(re.search(r"\b(IR|infrared)\b", name, re.I)))


def usb(dev):
    """Kennung am USB-Anschluss, etwa 413c:c015."""
    d = os.path.realpath(f"/sys/class/video4linux/{os.path.basename(dev)}/device")
    while d.startswith("/sys/devices/"):
        try:
            return f"{Path(d, 'idVendor').read_text().strip()}:{Path(d, 'idProduct').read_text().strip()}".lower()
        except OSError:
            d = os.path.dirname(d)
    return ""


def external(dev, name):
    """Angesteckt oder eingebaut? Der Rechner weiß das vom USB-Anschluss, sonst hilft der Name."""
    if re.search(r"integrated|internal|built.?in", name, re.I):
        return False
    d = os.path.realpath(f"/sys/class/video4linux/{os.path.basename(dev)}/device")
    while d.startswith("/sys/devices/"):
        try:
            return Path(d, "removable").read_text().strip() != "fixed"
        except OSError:
            d = os.path.dirname(d)
    return False


def cams(every=False):
    """Infrarot-Kameras für Windows Hello, erkennbar daran, dass sie nur Graustufen liefern. Eine angesteckte steht vorn.
    Es schaut immer nur eine: die angesteckte, und unterwegs die eingebaute."""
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
            i = usb(dev)
            ir = infrared(name, fm, i)
            if ir or (every and fm):
                l.append({"dev": dev, "name": name, "ext": external(dev, name), "plain": ir and fm == {NV}, **({"ir": ir, "usb": i, "fm": sorted(x.decode(errors="replace").strip() for x in fm)} if every else {})})
        except OSError:
            continue
        finally:
            os.close(fd)
    return sorted(l, key=lambda c: not c["ext"])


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


def frames(l, end):
    """Bilder der ersten Kamera, die wirklich welche liefert. Die nächste kommt nur dran, wenn diese stumm bleibt."""
    import cv2
    for cam in l:
        c, got, t0 = cv2.VideoCapture(cam["dev"], cv2.CAP_V4L2), False, time.monotonic()
        try:
            while c.isOpened() and time.monotonic() < end:
                ok, im = c.read()
                if ok:
                    if not got:
                        got = True
                        t0 = time.monotonic()
                    # Die Dell WB7022 liefert nach dem Öffnen erst einige farbige Bilder. Die zählen nie. Bleibt es dabei, ist es keine Infrarot-Kamera
                    if cam.get("plain") and colour(im):
                        if time.monotonic() - t0 > 2.5:
                            break
                        continue
                    yield cam, im
                elif not got and time.monotonic() - t0 > 1.5:
                    break
                else:
                    time.sleep(0.03)
        finally:
            c.release()
        if got:
            return


def colour(im):
    """Hat das Bild Farbe? Ein Infrarotbild hat keine."""
    if im is None or im.ndim < 3 or im.shape[2] < 3:
        return False
    a = im[::8, ::8].astype("int16")
    return bool(abs(a[:, :, 0] - a[:, :, 1]).mean() > 2 or abs(a[:, :, 1] - a[:, :, 2]).mean() > 2)


def known(f):
    """Angelernte Gesichter je Kamera."""
    try:
        return json.loads(f.read_text())["cams"]
    except (OSError, ValueError, KeyError):
        return {}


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
    eye, v, last, cam, seen, hint = Eye(True), [], 0, None, 0, "Schau in die Kamera und dreh den Kopf langsam ein wenig"
    tell("run", hint, 10)
    for cam, im in frames(l, time.monotonic() + 40):
        seen += 1
        x = eye.look(im)
        if x and time.monotonic() - last > 0.35:
            last = time.monotonic()
            v.append(x)
            tell("run", hint, 10 + 8 * len(v))
        if len(v) >= 11:
            break
    if not seen:
        return tell("bad", "Die Infrarot-Kamera liefert kein Bild. Falls ein anderes Programm sie gerade benutzt, bitte erst schließen")
    if len(v) < 6:
        return tell("bad", "Es war kein Gesicht zu erkennen. Bitte näher herangehen und noch einmal versuchen")
    if min(max(close(a, b) for b in v if b is not a) for a in v) < 0.35:
        return tell("bad", "Es waren verschiedene Gesichter im Bild. Bitte allein noch einmal versuchen")
    fd = os.open(f.with_suffix(".neu"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as fh:   # was andere Kameras gelernt haben, bleibt
        json.dump({"cams": {**known(f), cam["name"]: v}}, fh)
    f.with_suffix(".neu").replace(f)
    names = DIR / f"{u}.cams"   # nur die Namen der Kameras, für die Anzeige
    names.write_text(json.dumps(list(known(f)), ensure_ascii=False))
    names.chmod(0o644)
    return tell("done", "Dein Gesicht ist angelernt", 100)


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
        faces = [x for y in known(user_file(e.get("PAM_USER", ""))).values() for x in y]
    except (KeyError, ValueError):
        return 1
    l = cams()
    if not faces or not l or tries() >= LIMIT:
        return 1
    eye, n, seen = Eye(), 0, 0
    for _, im in frames(l, time.monotonic() + 5):
        v = eye.look(im)
        if v:
            seen += 1
            n = n + 1 if max(close(v, x) for x in faces) >= SAME else 0
            if n >= HITS:
                tries(clear=True)
                return 0
    if seen >= HITS:   # ein fremdes Gesicht zählt, ein leerer Stuhl nicht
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
        (DIR / f"{a[1]}.cams").unlink(missing_ok=True)
        STATE.unlink(missing_ok=True)
    else:
        print(json.dumps(cams(), ensure_ascii=False))
