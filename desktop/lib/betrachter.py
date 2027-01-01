"""Dokumente zum Ansehen vorbereiten und mit dem richtigen Programm öffnen.
Word, Excel und PowerPoint werden mit den Programmen der ArtCraft-Suite in Seiten (PDF) umgewandelt. Das Original bleibt unberührt,
die Seiten liegen im Zwischenspeicher, bis sich die Datei ändert."""
import hashlib
import json
import os
import shutil
import subprocess
import threading
import time
from pathlib import Path

CACHE = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "raidpool-os" / "seiten"
TEXT = "docx doc docm dotx odt rtf tex".split()
TAB = "xlsx xlsm xlsb xls ods".split()
FOLIE = "pptx ppt ppsx potx odp deckcraft".split()
BILD = "jpg jpeg png webp gif bmp tif tiff heic avif psd".split()
FILM = "mp4 mkv mov avi webm m4v mts".split()
TON = "mp3 flac wav ogg m4a opus aac".split()
# Endung → Programm der ArtCraft-Suite zum Bearbeiten
CRAFT = {**dict.fromkeys(TEXT, "wordcraft"), **dict.fromkeys([*TAB, "csv", "tsv"], "gridcraft"), **dict.fromkeys(FOLIE, "deckcraft"), "pdf": "pdfcraft",
         **dict.fromkeys(BILD, "photocraft"), "svg": "vectorcraft", **dict.fromkeys(FILM, "filmcraft"), **dict.fromkeys(TON, "soundcraft")}
NAME = {"wordcraft": "WordCraft", "gridcraft": "GridCraft", "deckcraft": "DeckCraft", "pdfcraft": "PdfCraft"}
MIT = {}   # Datei → Programm, mit dem sie gleich geöffnet werden soll
ONE = threading.Lock()


def ext(name):
    return name.rsplit(".", 1)[-1].lower() if "." in name else ""


def befehl(tool, src, out):
    if tool == "gridcraft":   # alle Blätter, auf die Seitenbreite gebracht
        return ["gridcraft-cli", "run", "--region", "de-DE", "--in", src, "--cmd", "file.exportPdf=" + json.dumps({"path": out, "sheets": "all", "fitToPage": True})]
    return [tool + "-cli", "convert", src, out]


def aufraeumen(limit=400 << 20):
    fs = sorted((f for f in CACHE.rglob("*") if f.is_file()), key=lambda f: f.stat().st_atime, reverse=True)
    n = 0
    for f in fs:
        n += f.stat().st_size
        if n > limit or time.time() - f.stat().st_atime > 30 * 86400:
            f.unlink(missing_ok=True)
    for d in CACHE.glob("*"):
        if d.is_dir() and not any(d.iterdir()):
            d.rmdir()


def hier(server, off, real, root, path, stamp=""):
    """Datei auf diesem Gerät: das Original, die Offline-Kopie oder einmal vom Server geholt."""
    if f := real(server, off, root, path):
        return f
    d = CACHE / hashlib.sha1(f"{root}/{path}|{stamp}".encode()).hexdigest()[:20]
    f = d / os.path.basename(path)
    if not stamp or not f.exists():
        server.download(root, path, str(f))
    os.utime(f, (time.time(), f.stat().st_mtime))
    return str(f)


def seiten(src):
    """Pfad der PDF-Fassung."""
    e = ext(src)
    if e == "pdf":
        return src
    tool = {**dict.fromkeys(TEXT, "wordcraft"), **dict.fromkeys(TAB, "gridcraft"), **dict.fromkeys(FOLIE, "deckcraft")}.get(e)
    if not tool:
        raise ValueError("Für diese Art gibt es keine Ansicht")
    st = os.stat(src)
    out = CACHE / (hashlib.sha1(f"{src}|{st.st_mtime_ns}|{st.st_size}|1".encode()).hexdigest()[:24] + ".pdf")
    with ONE:
        if out.exists():
            os.utime(out)
            return str(out)
        if not shutil.which(tool + "-cli"):
            raise ValueError(f"Für die Ansicht fehlt {NAME[tool]}. Es lässt sich im Marktplatz installieren.")
        CACHE.mkdir(parents=True, exist_ok=True)
        tmp = str(out)[:-4] + ".neu.pdf"
        try:
            r = subprocess.run(["nice", *befehl(tool, src, tmp)], capture_output=True, text=True, timeout=90, check=False)
        except subprocess.TimeoutExpired:
            raise ValueError("Die Umwandlung dauert zu lange. Öffne die Datei mit dem Programm.") from None
        if r.returncode or not os.path.exists(tmp) or not os.path.getsize(tmp):
            Path(tmp).unlink(missing_ok=True)
            raise ValueError(f"{NAME[tool]} kann diese Datei nicht lesen.")
        os.replace(tmp, out)
        aufraeumen()
    return str(out)


def programme(name):
    """Programme, die diese Art öffnen können. Das erste ist für „Bearbeiten“ vorgesehen."""
    from gi.repository import Gio  # noqa: PLC0415
    kind = Gio.content_type_guess(name, None)[0]
    apps = {a.get_id(): a for a in Gio.AppInfo.get_all() if a.get_id()}
    std = Gio.AppInfo.get_default_for_type(kind, False)
    ids = [i for i in apps if CRAFT.get(ext(name), "–") in i.lower() and "nightly" not in i.lower()]
    ids += [a.get_id() for a in ([std] if std else []) + list(Gio.AppInfo.get_recommended_for_type(kind)) + list(Gio.AppInfo.get_fallback_for_type(kind))]
    own = ("raidpool-dateien.desktop", "raidpool-files.desktop", "raidpool-dokumente.desktop")
    return [{"id": i, "name": apps[i].get_display_name(), "craft": CRAFT.get(ext(name), "–") in i.lower()} for i in dict.fromkeys(ids) if i in apps and i not in own][:12]


def starten(path, app=""):
    """Öffnen mit dem gewählten Programm, sonst mit dem aus der ArtCraft-Suite, sonst mit dem, das Linux vorsieht."""
    from gi.repository import Gio  # noqa: PLC0415
    l = programme(path)
    i = app or next((a["id"] for a in l if a["craft"]), "") or (l[0]["id"] if l else "")
    if not i:
        raise ValueError("Kein Programm für diese Art von Datei gefunden")
    a = next((x for x in Gio.AppInfo.get_all() if x.get_id() == i), None)
    if not a or not a.get_filename():
        raise ValueError("Das Programm gibt es nicht mehr")
    subprocess.Popen(["gio", "launch", a.get_filename(), path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
