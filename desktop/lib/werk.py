"""Speicher, Auslastung und Sicherung für die eigenen Programme. Die Werte dieses Laptops kommen direkt aus dem System, die des Servers
aus RAIDPool, dem Proxmox Manager und Home Assistant, über die Anmeldung der Startseite. Der letzte Stand bleibt für unterwegs hier."""
import asyncio
import json
import os
import shutil
import time
from pathlib import Path
from urllib.parse import urlencode

import aiohttp
from aiohttp import web

NETZ = (aiohttp.ClientError, asyncio.TimeoutError, OSError)
TICK = os.sysconf("SC_CLK_TCK")
SEITE = os.sysconf("SC_PAGE_SIZE")
DATEI = {"ext4", "ext3", "xfs", "btrfs", "vfat", "exfat", "ntfs3", "fuseblk", "f2fs"}


class Laptop:
    """Verbrauch zwischen zwei Abfragen. Gemessen wird nur, solange jemand hinsieht."""

    def __init__(self):
        self.alt = None

    @staticmethod
    def roh():
        cpu = [int(x) for x in Path("/proc/stat").read_text().split("\n", 1)[0].split()[1:9]]
        netz = [0, 0]
        for z in Path("/proc/net/dev").read_text().splitlines()[2:]:
            n, w = z.split(":", 1)
            if not n.strip().startswith(("lo", "docker", "veth", "virbr", "br-", "vnet")):
                w = w.split()
                netz[0] += int(w[0])
                netz[1] += int(w[8])
        platte = [0, 0]
        for z in Path("/proc/diskstats").read_text().splitlines():
            w = z.split()
            if (Path("/sys/block") / w[2]).exists() and not w[2].startswith(("loop", "dm-", "zram", "ram")):
                platte[0] += int(w[5]) * 512
                platte[1] += int(w[9]) * 512
        p = {}
        for d in os.listdir("/proc"):
            if d.isdigit():
                try:
                    s = Path(f"/proc/{d}/stat").read_text()
                    w = s[s.rindex(")") + 2:].split()
                    p[int(d)] = (s[s.index("(") + 1:s.rindex(")")], int(w[11]) + int(w[12]), int(w[21]) * SEITE, int(w[19]))
                except (OSError, ValueError, IndexError):
                    continue
        return {"t": time.monotonic(), "cpu": cpu, "netz": netz, "platte": platte, "p": p}

    @staticmethod
    def name(pid, kurz):
        """So, wie man das Programm kennt. Helfer zählen zu dem Programm, das sie gestartet hat."""
        try:
            c = Path(f"/proc/{pid}/cmdline").read_bytes().split(b"\0")[0].decode(errors="replace")
        except OSError:
            c = ""
        b = os.path.basename(c.split(" ")[0]) or kurz
        fest = {"chrome": "Google Chrome", "gnome-shell": "Schreibtisch", "raidpool-programm": "RAIDPool-Programme", "WebKitWebProcess": "Webfenster", "WebKitNetworkProcess": "Webfenster", "python3": "Hintergrunddienste", "python3.12": "Hintergrunddienste",
                "Xwayland": "Ältere Programme (Xwayland)", "qemu-system-x86_64": "Virtuelle Maschine", "pipewire": "Ton", "pipewire-pulse": "Ton", "wireplumber": "Ton", "code": "Visual Studio Code"}
        return fest.get(b) or b

    @staticmethod
    def warm():
        t = []
        for h in Path("/sys/class/hwmon").glob("hwmon*") if Path("/sys/class/hwmon").is_dir() else []:
            try:
                if (h / "name").read_text().strip() in ("coretemp", "k10temp", "zenpower", "cpu_thermal"):
                    t += [int(f.read_text()) / 1000 for f in h.glob("temp*_input")]
            except (OSError, ValueError):
                continue
        return round(max(t)) if t else None

    def stand(self):
        n, a = self.roh(), self.alt
        if not a or n["t"] - a["t"] > 30:
            time.sleep(.4)
            a, n = n, self.roh()
        self.alt = n
        dt = max(.05, n["t"] - a["t"])
        d = [y - x for x, y in zip(a["cpu"], n["cpu"], strict=True)]
        alles = max(1, sum(d))
        m = {z.split(":")[0]: int(z.split()[1]) * 1024 for z in Path("/proc/meminfo").read_text().splitlines()[:30]}
        kerne, prog = os.cpu_count() or 1, {}
        for pid, (kurz, c, mem, seit) in n["p"].items():
            if mem < 4 << 20:
                continue
            alt = a["p"].get(pid)
            x = prog.setdefault(self.name(pid, kurz), [0, 0, 0])
            x[0] += max(0, c - alt[1]) / TICK / dt / kerne * 100 if alt and alt[3] == seit else 0
            x[1] += mem
            x[2] += 1
        return {"cpu": 100 * (alles - d[3] - d[4]) / alles, "kerne": kerne, "warm": self.warm(), "mem": m["MemTotal"] - m["MemAvailable"], "mem_max": m["MemTotal"],
                "netz": [max(0, (y - x) / dt) for x, y in zip(a["netz"], n["netz"], strict=True)], "platte": [max(0, (y - x) / dt) for x, y in zip(a["platte"], n["platte"], strict=True)],
                "prog": sorted(({"n": k, "cpu": v[0], "mem": v[1], "anz": v[2]} for k, v in prog.items()), key=lambda x: -x["cpu"])[:60]}

    @staticmethod
    def platten():
        out, da = [], set()
        for z in Path("/proc/self/mounts").read_text().splitlines():
            dev, ort, art = z.split()[:3]
            ort = ort.encode().decode("unicode_escape").encode("latin-1", "ignore").decode("utf-8", "replace")
            if art not in DATEI or dev in da or ort.startswith(("/boot", "/snap", "/var/snap")):
                continue
            da.add(dev)
            try:
                u = shutil.disk_usage(ort)
            except OSError:
                continue
            if u.total:
                out.append({"n": "Dieser Laptop" if ort == "/" else os.path.basename(ort), "ort": ort, "max": u.total, "voll": u.used, "frei": u.free, "haupt": ort == "/"})
        return sorted(out, key=lambda x: not x["haupt"])


class Werk:
    def __init__(self, app, datei, weg=()):
        self.app, self.datei, self.aus = app, datei, (*NETZ, *weg)
        self.laptop, self.slugs, self.stats, self.zu = Laptop(), {}, {}, asyncio.Lock()
        try:
            self.d = json.loads(datei.read_text())
        except (OSError, ValueError):
            self.d = {}

    def halte(self):
        n = self.datei.with_suffix(".neu")
        n.write_text(json.dumps(self.d, ensure_ascii=False))
        n.chmod(0o600)
        n.replace(self.datei)

    # ---- Wege zum Server ----

    async def sup(self, s, pfad, art="get", **mehr):
        return await self.app.ask(s, {"type": "supervisor/api", "endpoint": pfad, "method": art, **mehr})

    async def apps(self, s):
        if time.time() - self.slugs.get("t", 0) > 300:
            l = (await self.sup(s, "/addons"))["addons"]
            self.slugs = {"t": time.time(), "l": [{"slug": a["slug"], "n": a["name"], "an": a["state"] == "started"} for a in l], "u": {}}
        return self.slugs["l"]

    async def api(self, s, app, pfad, body=None, **q):
        """Anfrage an RAIDPool oder den Proxmox Manager, auf demselben Weg wie ihre Oberfläche in Home Assistant."""
        a = next((a for a in await self.apps(s) if a["slug"].endswith({"raidpool": "raidpool", "proxmox": "proxmox_manager"}[app])), None)
        if not a or not a["an"]:
            raise ValueError("RAIDPool läuft nicht" if app == "raidpool" else "Der Proxmox Manager läuft nicht")
        if a["slug"] not in self.slugs["u"]:
            i = await self.sup(s, f"/addons/{a['slug']}/info")
            self.slugs["u"][a["slug"]] = (i.get("ingress_url") or i["ingress_entry"] + "/").rstrip("/") + "/"
        u = self.app.o["intern"] + self.slugs["u"][a["slug"]] + "api/" + pfad + ("?" + urlencode(q) if q else "")
        for frisch in (False, True):
            h = {"Cookie": "ingress_session=" + await self.app.ingress(s, frisch), "X-PVM": "1"}
            async with self.app.http.request("POST" if body is not None else "GET", u, json=body, headers=h, timeout=aiohttp.ClientTimeout(total=40)) as r:
                if r.status == 401 and not frisch:
                    continue
                d = await r.json(content_type=None) if "json" in r.headers.get("Content-Type", "") else {}
                if r.status >= 400:
                    raise ValueError((d or {}).get("error") or "Der Server hat das abgelehnt")
                return d
        raise ValueError("Der Server hat das abgelehnt")

    async def vielleicht(self, f, sonst=None):
        try:
            return await f
        except (*self.aus, ValueError, KeyError, StopIteration):
            return sonst

    # ---- Anfragen ----

    async def gehe(self, q, was):
        s = q["mit"] if "refresh" in q["mit"] else None
        if q.method == "POST":
            return web.json_response(await self.tu(s, await q.json()))
        f = {"speicher": self.speicher, "last": self.last, "sicherung": self.sicherung, "ordner": self.ordner, "staende": self.staende}.get(was)
        if not f:
            raise web.HTTPNotFound()
        return web.json_response(await f(s, q.query), headers={"Cache-Control": "no-store"})

    async def merke(self, k, f, alt, s):
        """Frisch vom Server, sonst der letzte Stand."""
        da = self.d.get(k)
        if alt or not s:
            return {"s": da and da["v"], "t": da and da["t"], "off": bool(da) and not s, "server": bool(s)}
        try:
            v = await f
        except ValueError as e:
            return {"s": None, "server": True, "fehler": str(e)}
        except self.aus:
            return {"s": da and da["v"], "t": da and da["t"], "off": True, "server": True}
        self.d[k] = {"t": time.time(), "v": v}
        self.halte()
        return {"s": v, "t": time.time(), "off": False, "server": True}

    async def speicher(self, s, q):
        async def f():
            p = await self.api(s, "raidpool", "pools")
            d, r, v, b = await asyncio.gather(*(self.vielleicht(self.api(s, "raidpool", x)) for x in ("disks", "rep/status", "versions/status", "backup/status")))
            return {"pools": p, "disks": d or [], "rep": r or {}, "staende": v or {}, "sicherung": b or {}}
        alt = bool(q.get("alt"))
        return {**await self.merke("speicher", None if alt or not s else f(), alt, s), "hier": await asyncio.to_thread(self.laptop.platten)}

    async def last(self, s, q):
        hier = await asyncio.to_thread(self.laptop.stand)
        if not s:
            return {"hier": hier, "s": None}

        async def f():
            o, l = await asyncio.gather(self.vielleicht(self.api(s, "proxmox", "overview")), self.vielleicht(self.api(s, "raidpool", "live")))
            if not o and not l:
                return None
            n = ((o or {}).get("nodes") or [{}])[0]
            sy, pl = (l or {}).get("system") or {}, (l or {}).get("disks") or []
            g = [x for x in (o or {}).get("guests") or [] if x.get("status") == "running"]
            return {"cpu": n["cpu"] * 100 if n else sy.get("cpu", 0), "mem": n["mem"] if n else sy.get("mem_used", 0), "mem_max": n["maxmem"] if n else sy.get("mem_total", 1), "warm": ((o or {}).get("hw") or {}).get(n.get("name"), {}).get("cpu_temp") if n else None,
                    "netz": [sum((x.get("rates") or {}).get(k) or 0 for x in g) for k in ("netin", "netout")], "platte": [sum(x.get(k) or 0 for x in pl) for k in ("read", "write")],
                    "prog": [{"n": x["name"], "s": "VM" if x["type"] == "qemu" else "Container", "cpu": x["cpu"] * 100, "mem": x["mem"]} for x in g] + list(self.stats.values())}
        v = await self.vielleicht(f())
        if v and time.time() - self.slugs.get("s", 0) > 45 and not self.zu.locked():
            self.neben = asyncio.create_task(self.vielleicht(self.messe(s)))
        return {"hier": hier, "s": v}

    async def messe(self, s):
        """Verbrauch der Apps in Home Assistant. Das dauert je App eine Sekunde und läuft deshalb nebenher."""
        async with self.zu:
            self.slugs["s"] = time.time()
            for a in [a for a in await self.apps(s) if a["an"]]:
                v = await self.vielleicht(self.sup(s, f"/addons/{a['slug']}/stats"))
                if v:
                    self.stats[a["slug"]] = {"n": a["n"], "s": "App in Home Assistant", "cpu": v.get("cpu_percent") or 0, "mem": v.get("memory_usage") or 0}
                else:
                    self.stats.pop(a["slug"], None)

    async def sicherung(self, s, q):
        async def f():
            d, h = await asyncio.gather(self.vielleicht(self.api(s, "raidpool", "backup/status")), self.vielleicht(self.app.ask(s, {"type": "backup/info"})))
            if d is None and h is None:
                raise ValueError("RAIDPool und Home Assistant geben gerade keine Auskunft")
            return {"dateien": d, "ha": h and {k: h.get(k) for k in ("state", "last_attempted_automatic_backup", "last_completed_automatic_backup", "next_automatic_backup")}
                    | {"l": [{"n": x.get("name"), "t": x.get("date"), "wo": {k: (v or {}).get("size") for k, v in (x.get("agents") or {}).items()}, "halb": bool(x.get("failed_addons") or x.get("failed_agent_ids"))} for x in sorted(h.get("backups") or [], key=lambda x: str(x.get("date")), reverse=True)[:12]]}}
        alt = bool(q.get("alt"))
        return await self.merke("sicherung", None if alt or not s else f(), alt, s)

    async def ordner(self, s, q):
        if not s:
            raise ValueError("Dafür braucht es die Verbindung zu deinem Server")
        if not q.get("pool"):
            return {"l": (await self.api(s, "raidpool", "versions/status")).get("folders") or []}
        return {"l": (await self.api(s, "raidpool", "versions/browse", pool=q["pool"], path=q.get("path", ""))).get("items") or []}

    async def staende(self, s, q):
        if not s:
            raise ValueError("Dafür braucht es die Verbindung zu deinem Server")
        return {"l": (await self.api(s, "raidpool", "versions/list", pool=q["pool"], path=q["path"])).get("versions") or []}

    async def tu(self, s, d):
        if not s:
            raise ValueError("Dafür braucht es die Verbindung zu deinem Server")
        try:
            if d["do"] == "sichern":
                await self.api(s, "raidpool", "backup/run", {"id": d["id"]})
            elif d["do"] == "abbrechen":
                await self.api(s, "raidpool", "backup/cancel", {})
            elif d["do"] == "ha":
                await self.app.ask(s, {"type": "backup/generate_with_automatic_settings"})
            elif d["do"] == "zurueck":
                await self.api(s, "raidpool", "versions/restore", {"pool": d["pool"], "path": d["path"], "snap": d["snap"], "mode": "copy" if d.get("kopie") else "replace"})
            else:
                raise ValueError("Unbekannte Aktion")
        except self.aus:
            raise ValueError("Dein Server ist gerade nicht erreichbar") from None
        return {"ok": True}
