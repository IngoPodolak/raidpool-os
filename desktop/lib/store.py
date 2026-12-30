"""Programme für den Laptop aus Flathub, derselben Quelle, aus der auch Zorins „Software“ lädt.
Das Verzeichnis liegt auf dem Gerät und lässt sich deshalb auch ohne Internet durchsuchen."""
import asyncio
import gzip
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path("/var/lib/flatpak/appstream/flathub/x86_64/active")
LANG = "{http://www.w3.org/XML/1998/namespace}lang"
ID = re.compile(r"[A-Za-z_][\w-]*(\.[A-Za-z0-9_][\w-]*)+")
CATS = {"AudioVideo": "media", "Audio": "media", "Video": "media", "Graphics": "art", "Photography": "art", "Office": "office", "Finance": "office", "Game": "game", "Network": "net", "Education": "learn", "Science": "learn",
        "Development": "dev", "Utility": "tool", "System": "tool", "Settings": "tool"}
# Auswahl für die erste Seite, nur was es im Verzeichnis gibt, wird gezeigt
TOP = ["com.spotify.Client", "org.gimp.GIMP", "org.signal.Signal", "org.mozilla.firefox", "org.mozilla.Thunderbird", "com.github.IsmaelMartinez.teams_for_linux", "org.blender.Blender", "com.valvesoftware.Steam", "org.inkscape.Inkscape",
       "com.obsproject.Studio", "org.kde.kdenlive", "org.darktable.Darktable", "org.freecad.FreeCAD", "com.bambulab.BambuStudio", "com.discordapp.Discord", "org.telegram.desktop", "com.bitwarden.desktop", "org.audacityteam.Audacity",
       "org.kde.krita", "org.videolan.VLC", "tv.plex.PlexDesktop", "org.jdownloader.JDownloader", "org.remmina.Remmina", "com.usebottles.bottles"]


def text(c, tag):
    """Deutsche Fassung, sonst die ohne Sprachangabe."""
    d = ""
    for x in c.findall(tag):
        g = x.get(LANG)
        if g == "de" and x.text:
            return x.text.strip()
        if not g and x.text and not d:
            d = x.text.strip()
    return d


def parse(fh):
    l = []
    for _, c in ET.iterparse(fh):
        if c.tag != "component":
            continue
        if c.get("type") in ("desktop", "desktop-application", "console-application"):
            b = c.find("bundle")
            i = (b.text or "").split("/") if b is not None else []
            if len(i) == 4 and i[0] == "app" and ID.fullmatch(i[1]):
                cats = [x.text for x in c.findall("categories/category")]
                icon = next((x.text for x in c.findall("icon") if x.get("type") == "cached" and x.text), "")
                dev = c.find("developer/name")
                l.append({"id": i[1], "b": i[3], "n": text(c, "name"), "s": text(c, "summary"), "c": sorted({CATS[x] for x in cats if x in CATS}), "i": icon if re.fullmatch(r"[\w.+-]+\.png", icon or "") else "",
                          "d": (dev.text if dev is not None else text(c, "developer_name")) or ""})
        c.clear()
    return sorted(l, key=lambda x: x["n"].lower())


class Store:
    def __init__(self):
        self.at, self.list, self.jobs, self.lock = 0, [], {}, asyncio.Lock()

    async def catalog(self):
        f = ROOT / "appstream.xml.gz"
        try:
            at = f.stat().st_mtime
        except OSError:
            return []
        async with self.lock:
            if at != self.at:
                def read():
                    with gzip.open(f) as fh:
                        return parse(fh)
                self.list, self.at = await asyncio.to_thread(read), at
        return self.list

    async def installed(self):
        p = await asyncio.create_subprocess_exec("flatpak", "list", "--app", "--columns=application", stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
        return {x.strip() for x in (await p.communicate())[0].decode().splitlines() if ID.fullmatch(x.strip())}

    async def page(self, q="", cat=""):
        """Treffer: der Name zählt mehr als die Beschreibung. Ohne Suche und Rubrik kommt die Auswahl."""
        l, q = await self.catalog(), q.strip().lower()
        try:
            have = await self.installed()
        except OSError:
            have = set()
        if cat == "own":
            hit = [x for x in l if x["id"] in have]
        elif q:
            def rank(x):
                n = x["n"].lower()
                return 0 if n == q else 1 if n.startswith(q) else 2 if q in n else 3 if q in x["id"].lower() else 4 if q in x["s"].lower() else 9
            hit = sorted((x for x in l if rank(x) < 9), key=lambda x: (rank(x), len(x["n"])))
        elif cat:
            hit = [x for x in l if cat in x["c"]]
            hit.sort(key=lambda x: (x["id"] not in TOP, x["n"].lower()))
        else:
            by = {x["id"]: x for x in l}
            hit = [by[i] for i in TOP if i in by]
        return {"n": len(l), "list": [{**x, "on": x["id"] in have, "job": self.jobs.get(x["id"])} for x in hit[:120]]}

    def icon(self, name):
        if re.fullmatch(r"[\w.+-]+\.png", name):
            for s in ("128x128", "64x64"):
                if (f := ROOT / "icons" / s / name).is_file():
                    return f
        return None

    async def change(self, i, on, tell=lambda t, bad: None):
        a = next((x for x in await self.catalog() if x["id"] == i), None)
        if not a or self.jobs.get(i) == "run":
            raise ValueError("Dieses Programm steht gerade nicht zur Verfügung")
        self.jobs[i] = "run"

        async def work():
            ref = f"app/{i}/x86_64/{a['b']}"
            cmd = ["install", "--system", "-y", "--noninteractive", "--or-update", "flathub", ref] if on else ["uninstall", "-y", "--noninteractive", ref]
            p = await asyncio.create_subprocess_exec("flatpak", *cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
            t = (await p.communicate())[0].decode(errors="replace")
            self.jobs.pop(i, None)
            if p.returncode:
                self.jobs[i] = "bad"
                print(json.dumps({"flatpak": i, "text": t[-400:]}), flush=True)
        self.task = asyncio.create_task(work())
