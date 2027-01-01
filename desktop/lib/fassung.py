"""Woher es ein Programm noch gibt: als Paket der Grundlage (apt) oder als Snap. Gehört zum Marktplatz (store.py).
Installiert wird über einen festen Dienst mit Systemrechten, paket.py prüft dort alles noch einmal."""
import asyncio
import gzip
import http.client
import json
import re
import socket
from pathlib import Path
from urllib.parse import quote

YAML = [Path("/var/lib/swcatalog/yaml"), Path("/var/lib/app-info/yaml"), Path("/var/lib/apt/lists")]
SNAPD = Path("/run/snapd.socket")
NAME = re.compile(r"[a-z0-9][a-z0-9.-]{1,80}")


def files():
    """Verzeichnisse der Paketquellen, jede Datei nur einmal."""
    return sorted({p.resolve() for d in YAML if d.is_dir() for p in d.glob("*Components-amd64.yml.gz")} | {p.resolve() for d in YAML[:2] if d.is_dir() for p in d.glob("*.yml.gz")})


def lies(fh):
    """AppStream als YAML, aber nur die Zeilen, die hier zählen. Ein voller Leser bräuchte für 18 MB zu lange."""
    l, c, ort = [], {}, ""
    for z in [*fh, "---\n"]:
        if z.startswith("---"):
            if c.get("Type") == "desktop-application" and NAME.fullmatch(c.get("Package", "")):
                l.append({"id": re.sub(r"\.desktop$", "", c.get("ID", "")), "pkg": c["Package"], "n": c.get("Name.de") or c.get("Name.C", ""), "s": c.get("Summary.de") or c.get("Summary.C", ""), "app": c.get("app") or re.sub(r"(\.desktop)?$", ".desktop", c.get("ID", ""), count=1)})
            c, ort = {}, ""
        elif z[0] not in " -\n":
            k, _, v = z.rstrip("\n").partition(":")
            ort = k
            if v.strip():
                c[k] = v.strip().strip("'\"")
        elif ort in ("Name", "Summary") and (m := re.match(r"  (C|de): (.+)", z)):
            c[f"{ort}.{m[1]}"] = m[2].strip().strip("'\"")
        elif ort == "Launchable" and "app" not in c and (m := re.match(r"\s+- (\S+\.desktop)$", z)):
            c["app"] = m[1]
    return l


def alle(quellen):
    seen, l = set(), []
    for f in quellen:
        try:
            with gzip.open(f, "rt", encoding="utf-8", errors="replace") as fh:
                for x in lies(fh):
                    if (x["id"], x["pkg"]) not in seen:
                        seen.add((x["id"], x["pkg"]))
                        l.append(x)
        except (OSError, EOFError):
            continue
    return l


def glatt(i):
    return i.lower().removesuffix(".desktop")


class Snapd(http.client.HTTPConnection):
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(8)
        self.sock.connect(str(SNAPD))


def frag(pfad):
    c = Snapd("localhost")
    try:
        c.request("GET", pfad)
        return json.loads(c.getresponse().read()).get("result") or []
    finally:
        c.close()


def snap(name, ids):
    """Das gleiche Programm als Snap: dieselbe Kennung, oder derselbe Name von einem geprüften Herausgeber."""
    if not SNAPD.exists():
        return None
    try:
        l = frag("/v2/find?q=" + quote(name))
        da = {x["name"]: x for x in frag("/v2/snaps")}
    except (OSError, ValueError, http.client.HTTPException):
        return None
    for x in l:
        gleich = {glatt(i) for i in x.get("common-ids") or []} & ids
        echt = (x.get("publisher") or {}).get("validation") in ("verified", "starred")
        if NAME.fullmatch(x.get("name", "")) and (gleich or echt and (x.get("title") or "").lower() == name.lower()):
            return {"k": "snap", "id": x["name"], "v": x.get("version", ""), "gr": x.get("download-size", 0), "von": (x.get("publisher") or {}).get("display-name", ""), "on": x["name"] in da, "app": f"{x['name']}_{x['name']}.desktop"}
    return None


class Pakete:
    def __init__(self):
        self.at, self.list, self.by = None, [], {}

    async def laden(self):
        def stand():
            return [(str(f), f.stat().st_mtime) for f in files()]
        at = await asyncio.to_thread(stand)
        if at != self.at:
            self.list = await asyncio.to_thread(alle, [f for f, _ in at])
            self.by = {glatt(x["id"]): x for x in reversed(self.list)}
            self.at = at
        return self.list

    def zu(self, i):
        return self.by.get(glatt(i))

    async def da(self):
        try:
            p = await asyncio.create_subprocess_exec("dpkg-query", "-W", "-f", "${db:Status-Status} ${Package}\n", stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL)
            return {z.split(" ", 1)[1] for z in (await p.communicate())[0].decode().splitlines() if z.startswith("installed ")}
        except OSError:
            return set()

    async def genau(self, pkg):
        """Version und Größe der Fassung, die apt nehmen würde."""
        try:
            p = await asyncio.create_subprocess_exec("apt-cache", "show", "--no-all-versions", pkg, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL, env={"LC_ALL": "C", "PATH": "/usr/bin:/bin"})
            t = (await p.communicate())[0].decode(errors="replace")
        except OSError:
            return {"v": "", "gr": 0}
        v, g = re.search(r"^Version: (?:\d+:)?(\S+)", t, re.M), re.search(r"^Size: (\d+)", t, re.M)
        return {"v": v[1] if v else "", "gr": int(g[1]) if g else 0}
