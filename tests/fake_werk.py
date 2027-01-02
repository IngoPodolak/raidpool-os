"""Nachgestellter Server für Speicher, Auslastung und Sicherung: faelsche(Werk, app) ersetzt nur die Wege dorthin. Liegt AUS da, ist er weg."""
import math
import os
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path

import aiohttp

AUS = Path(os.environ.get("TMPDIR", "/tmp")) / "fake_werk_aus"
LOG, TB, LAUF = [], 10 ** 12, {}


def pfad(app, p, body, q):
    j, t = time.time(), 86400
    if p == "pools":
        m = lambda i, n, v, b, st: {"disk": f"/dev/sd{i}", "label": n, "available": True, "smart_state": st, "usage": {"total": v * TB, "used": b * TB}}  # noqa: E731
        return [{"id": "p1", "name": "Pool", "space": {"total": 24 * TB, "free": 9.1 * TB, "pool_logical": 8.2 * TB, "pool_stored": 12.6 * TB, "duplication_overhead": 4.4 * TB, "other": 2.3 * TB}, "dup": {"under": 120},
                 "members": [m("a", "Platte 1", 8, 5.3, "ok"), m("b", "Platte 2", 8, 7.6, "warnung"), m("c", "Platte 3", 8, 2, "ok")], "cache": {"active": True, "usage": {"total": TB, "bytes": .3 * TB}}}]
    if p == "disks":
        return [{"path": f"/dev/sd{i}", "size": 8 * TB, "partitions": [{"pool": "p1"}], "smart": {"temperature": 34 + k} if k else {"standby": True}} for k, i in enumerate("abc")] + [{"path": "/dev/sdd", "size": 4 * TB, "partitions": []}]
    if p == "rep/status":
        return {"queue": 0}
    if p == "versions/status":
        return {"last_run": j - 5000, "folders": [{"pool": "p1", "pool_name": "Pool", "path": "Dokumente"}, {"pool": "p1", "pool_name": "Pool", "path": "Fotos"}]}
    if p == "versions/browse":
        b = q["path"]
        return {"items": [{"name": "Briefe", "path": b + "/Briefe", "dir": True}] * (b.count("/") == 0) + [{"name": n, "path": f"{b}/{n}", "dir": False, "versions": v, "deleted": d} for n, v, d in (("Haushalt.xlsx", 6, False), ("Brief.docx", 1, False), ("Alte Liste.txt", 3, True), ("Plan.pdf", 0, False))]}
    if p == "versions/list":
        return {"versions": [{"t": j - t * i * 2 - 3000, "size": 24000 - i * 900, "snap": f"s{i}"} for i in range(6)]}
    if p == "backup/status":
        r = {"job": "j1", "percent": min(99, (j - LAUF["t"]) * 9), "phase": "Dateien werden übertragen", "eta": 340} if LAUF.get("t") else None
        return {"running": r, "jobs": [{"id": "j1", "name": "Cloud", "enabled": True, "dest_text": "Speicher im Internet", "next": j + 30000, "last": {"t": j - 40000, "ok": True}}, {"id": "j2", "name": "Zweite Platte", "enabled": True, "dest_text": "Platte am USB", "last": {"t": j - 9 * t, "ok": False, "error": "Platte nicht angeschlossen"}}]}
    if p == "live":
        return {"system": {"cpu": 12}, "disks": [{"read": 3e6 * (1 + math.sin(j)), "write": 9e6, "busy": 4}]}
    if p == "overview":
        g = lambda i, n, a, c, m: {"vmid": i, "name": n, "type": a, "status": "running", "cpu": c, "mem": m * 1e9, "maxmem": 8e9, "rates": {"netin": 2e6, "netout": 4e5}}  # noqa: E731
        return {"nodes": [{"name": "n", "cpu": .23 + .1 * math.sin(j / 3), "mem": 21e9, "maxmem": 64e9}], "hw": {"n": {"cpu_temp": 51}}, "guests": [g(100, "Home Assistant", "qemu", .11, 6.1), g(101, "Windows", "qemu", .07, 7.4), g(102, "testlabor", "lxc", .01, .6)]}
    LOG.append([app, p, body])
    if p == "backup/run":
        LAUF["t"] = j
    if p == "backup/cancel":
        LAUF.clear()
    return {"ok": True}


def faelsche(W, app):
    async def api(self, s, a, p, body=None, **q):
        if AUS.exists():
            raise aiohttp.ClientError("weg")
        return pfad(a, p, body, q)

    async def sup(self, s, p, art="get", **m):
        if p == "/addons":
            return {"addons": [{"slug": x, "name": n, "state": "started"} for x, n in (("a_raidpool", "RAIDPool"), ("b_plex", "Plex"), ("c_immich", "Immich"))]}
        return {"cpu_percent": len(p) % 7, "memory_usage": len(p) * 2e7}
    W.api, W.sup = api, sup
    echt = app.ask

    async def ask(self, s, c):
        if AUS.exists():
            raise aiohttp.ClientError("weg")
        if c["type"] == "backup/info":
            n = datetime.now(timezone.utc)
            return {"state": "idle", "last_attempted_automatic_backup": (n - timedelta(hours=20)).isoformat(), "last_completed_automatic_backup": (n - timedelta(hours=20)).isoformat(), "next_automatic_backup": (n + timedelta(hours=4)).isoformat(),
                    "backups": [{"name": f"Automatische Sicherung {i + 1}", "date": (n - timedelta(days=i, hours=20)).isoformat(), "agents": {"hassio.local": {"size": 4.1e9}, **({"google_drive.x": {"size": 4.1e9}} if i % 2 == 0 else {})}, "failed_addons": [1] if i == 3 else []} for i in range(7)]}
        if c["type"].startswith("backup/"):
            LOG.append(["ha", c["type"], None])
            return {}
        return await echt(self, s, c)
    app.ask = ask
