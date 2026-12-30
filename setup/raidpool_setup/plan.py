"""Prüft die Angaben aus dem Setup. Alles, was später auf einer Kommandozeile oder in einer Datei landet, geht hier durch."""
import re

USER = re.compile(r"[a-z][a-z0-9_-]{0,30}")
HOST = re.compile(r"[a-z0-9]([a-z0-9-]{0,40}[a-z0-9])?")
RESERVED = {"root", "daemon", "bin", "sys", "sync", "games", "man", "lp", "mail", "news", "uucp", "proxy", "backup", "list", "irc", "nobody", "admin", "sudo", "gdm", "messagebus", "syslog"}


class Bad(ValueError):
    pass


def need(ok, text):
    if not ok:
        raise Bad(text)


def text(v, limit=200):
    v = str(v or "").strip()
    need(len(v) <= limit and not re.search(r"[\x00-\x1f\x7f]", v), "Eine Eingabe enthält unzulässige Zeichen")
    return v


def picks(catalog, part, ids):
    """Gewählte Programme samt dem, was sie voraussetzen."""
    known = {x["id"]: x for x in catalog[part]}
    want = [x["id"] for x in catalog[part] if x.get("must")]
    for i in ids or []:
        need(i in known, "Unbekanntes Programm")
        for n in [*known[i].get("needs", []), i]:
            if n not in want:
                want.append(n)
    return [known[i] for i in want]


def check(p, disks, catalog, ram_gb):
    need(isinstance(p, dict), "Ungültige Angaben")
    mode = p.get("mode")
    need(mode in ("desktop", "server"), "Bitte Server oder Laptop wählen")
    disk = next((d for d in disks if d["path"] == p.get("disk")), None)
    need(disk, "Bitte einen Datenträger wählen")
    need(p.get("erase") == disk["path"], "Bitte bestätigen, dass der Datenträger gelöscht wird")
    out = {"mode": mode, "disk": disk["path"], "apps": picks(catalog, mode, p.get("apps"))}
    pw = str(p.get("password") or "")
    need(8 <= len(pw) <= 200 and not re.search(r"[\x00-\x1f\x7f]", pw), "Das Passwort braucht mindestens 8 Zeichen")
    out["password"], out["name"] = pw, text(p.get("name"), 60)
    need(out["name"] and ":" not in out["name"] and "," not in out["name"], "Bitte einen Namen ohne Komma und Doppelpunkt eingeben")
    user = str(p.get("user") or "").strip().lower()
    need(USER.fullmatch(user), "Der Benutzername darf nur Kleinbuchstaben, Ziffern, - und _ enthalten")
    host = str(p.get("host") or ("raidpool" if mode == "server" else "raidpool-laptop")).strip().lower()
    need(HOST.fullmatch(host), "Der Gerätename darf nur Buchstaben, Ziffern und - enthalten")
    out.update(user=user, host=host)
    if mode == "desktop":
        need(user not in RESERVED, "Dieser Benutzername ist vergeben")
        need(disk["size"] >= 64e9, "Der Datenträger ist zu klein, nötig sind 64 GB")
        w = p.get("windows")
        if w:
            room, ram = int(w.get("disk", 0)), int(w.get("ram", 0))
            need(64 <= room <= disk["size"] / 1e9 - 60, "Für Windows bleibt so zu wenig Platz")
            need(4 <= ram <= max(4, ram_gb - 4), "Windows braucht 4 GB, und 4 GB müssen für RAIDPool OS bleiben")
            out["windows"] = {"disk": room, "ram": ram}
        out["crypt"] = bool(p.get("crypt"))
        out["ha"] = p.get("ha") if isinstance(p.get("ha"), dict) else None
    else:
        need(disk["size"] >= 100e9, "Der Datenträger ist zu klein, nötig sind 100 GB")
        need(ram_gb >= 7, "Der Server braucht mindestens 8 GB Arbeitsspeicher")
        out["restore"] = bool(p.get("restore"))
        r = str(p.get("remote") or "none")
        need(r in {x["id"] for x in catalog["remote"]}, "Unbekannter Fernzugriff")
        out["remote"], out["domain"] = r, ""
        if r == "cloudflare":
            d = str(p.get("domain") or "").strip().lower()
            need(re.fullmatch(r"([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}", d), "Bitte die Adresse für den Fernzugriff eingeben, z. B. ha.example.com")
            out["domain"] = d
            out["apps"].append(next(x for x in catalog["server"] if x["id"] == "cloudflared"))
    return out
