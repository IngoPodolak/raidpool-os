"""Programme für den Laptop aus Flathub, derselben Quelle, aus der auch Zorins „Software“ lädt.
Das Verzeichnis liegt auf dem Gerät und lässt sich deshalb auch ohne Internet durchsuchen."""
import asyncio
import gzip
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

import fassung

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
                rel = c.find("releases/release")
                l.append({"v": (rel.get("version") or "") if rel is not None else "", "id": i[1], "b": i[3], "n": text(c, "name"), "s": text(c, "summary"), "c": sorted({CATS[x] for x in cats if x in CATS}), "i": icon if re.fullmatch(r"[\w.+-]+\.png", icon or "") else "",
                          "d": (dev.text if dev is not None else text(c, "developer_name")) or ""})
        c.clear()
    return sorted(l, key=lambda x: x["n"].lower())


class Store:
    def __init__(self):
        self.at, self.list, self.jobs, self.lock = 0, [], {}, asyncio.Lock()
        self.pak = fassung.Pakete()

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
        pakete, deb = await self.pak.laden(), await self.pak.da()
        by_id = {x["id"].lower() for x in l}
        try:
            have = await self.installed()
        except OSError:
            have = set()
        if cat == "own":
            hit = [x for x in l if x["id"] in have or (p := self.pak.zu(x["id"])) and p["pkg"] in deb]
        elif q:
            def rank(x):
                n = x["n"].lower()
                return 0 if n == q else 1 if n.startswith(q) else 2 if q in n else 3 if q in x["id"].lower() else 4 if q in x["s"].lower() else 9
            # Was es nur als Paket gibt, gehört beim Suchen dazu
            nur = [{"id": "apt:" + x["pkg"], "n": x["n"], "s": x["s"], "c": [], "i": "", "d": "", "b": "", "v": "", "app": x["app"]} for x in pakete if fassung.glatt(x["id"]) not in by_id]
            hit = sorted((x for x in [*l, *nur] if rank(x) < 9), key=lambda x: (rank(x), len(x["n"])))
        elif cat:
            hit = [x for x in l if cat in x["c"]]
            hit.sort(key=lambda x: (x["id"] not in TOP, x["n"].lower()))
        else:
            by = {x["id"]: x for x in l}
            hit = [by[i] for i in TOP if i in by]
        return {"n": len(l), "snap": fassung.SNAPD.exists(), "list": [self.zeile(x, have, deb) for x in hit[:120]]}

    def zeile(self, x, have, deb):
        """Ein Treffer mit dem, was davon schon auf dem Laptop ist: art nennt die installierte Fassung."""
        job = self.jobs.get(x["id"])
        if x["id"].startswith("apt:"):
            on = x["id"][4:] in deb
            return {**x, "on": on, "art": "apt", "job": job, "mehr": False}
        p = self.pak.zu(x["id"])
        art = "flatpak" if x["id"] in have else "apt" if p and p["pkg"] in deb else ""
        return {**x, "on": bool(art), "art": art, "app": p["app"] if art == "apt" else x["id"] + ".desktop", "job": job, "mehr": bool(p) or fassung.SNAPD.exists()}

    async def wahl(self, i):
        """Alle Fassungen eines Programms mit Version und Größe."""
        a = next((x for x in await self.catalog() if x["id"] == i), None)
        if not a:
            raise ValueError("Dieses Programm steht gerade nicht zur Verfügung")
        await self.pak.laden()
        have, deb, p = await self.installed(), await self.pak.da(), self.pak.zu(i)
        l = [{"k": "flatpak", "id": i, "v": a["v"], "gr": 0, "von": a["d"], "on": i in have, "app": i + ".desktop"}]
        if p:
            l.append({"k": "apt", "id": p["pkg"], **await self.pak.genau(p["pkg"]), "von": "", "on": p["pkg"] in deb, "app": p["app"]})
        if s := await asyncio.to_thread(fassung.snap, a["n"], {fassung.glatt(i), *([fassung.glatt(p["id"])] if p else [])}):
            l.append(s)
        return {"id": i, "list": l}

    def icon(self, name):
        if re.fullmatch(r"[\w.+-]+\.png", name):
            for s in ("128x128", "64x64"):
                if (f := ROOT / "icons" / s / name).is_file():
                    return f
        return None

    async def paket(self, i, art, name, on):
        """Paket oder Snap über den Dienst mit Systemrechten. i ist der Eintrag im Marktplatz, an dem der Stand gezeigt wird."""
        if art not in ("apt", "snap") or not fassung.NAME.fullmatch(name) or self.jobs.get(i) == "run":
            raise ValueError("Dieses Programm steht gerade nicht zur Verfügung")
        self.jobs[i] = "run"

        async def work():
            p = await asyncio.create_subprocess_exec("systemctl", "start", f"raidpool-paket@{art}.{'rein' if on else 'raus'}.{name}.service", stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.PIPE)
            t = (await p.communicate())[1].decode(errors="replace")
            self.jobs.pop(i, None)
            if p.returncode:
                self.jobs[i] = "bad"
                print(json.dumps({art: name, "text": t[-400:]}), flush=True)
        self.task = asyncio.create_task(work())

    async def change(self, i, on, tell=lambda t, bad: None):
        if i.startswith("apt:"):
            return await self.paket(i, "apt", i[4:], on)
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
