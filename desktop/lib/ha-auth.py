#!/usr/bin/python3
"""Aufgerufen von PAM, wenn das örtliche Passwort nicht passt: Vielleicht wurde es in Home Assistant geändert.
Stimmt es dort, gilt es ab sofort auch hier und danach wieder ohne Verbindung."""
import json
import os
import re
import subprocess
import sys
import urllib.request


def post(url, data):
    q = urllib.request.Request(url, json.dumps(data).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(q, timeout=5) as r:
        return json.load(r)


def valid(ha, user, pw, post=post):
    me = "http://localhost:8790/"
    f = post(ha + "/auth/login_flow", {"client_id": me, "handler": ["homeassistant", None], "redirect_uri": me})["flow_id"]
    if not re.fullmatch(r"[0-9a-f]{32}", f):
        return False
    r = post(f"{ha}/auth/login_flow/{f}", {"client_id": me, "username": user, "password": pw})
    # Fragt Home Assistant nach dem zweiten Faktor, war das Passwort richtig. Hier am Gerät genügt es, wie das örtliche auch
    return r.get("type") == "create_entry" or (r.get("type") == "form" and r.get("step_id") == "mfa" and not r.get("errors"))


def main():
    user = os.environ.get("PAM_USER", "")
    if os.environ.get("PAM_TYPE") != "auth" or os.environ.get("PAM_RHOST"):   # nur am Gerät selbst
        return 1
    with open("/etc/raidpool-os/config.json") as fh:
        c = json.load(fh)
    name, ha = c.get("users", {}).get(user), c.get("ha", "")
    pw = sys.stdin.buffer.read(1024).rstrip(b"\0").decode()
    if not name or not ha or not pw or "\n" in pw or not valid(ha, name, pw):
        return 1
    if os.geteuid() == 0:
        subprocess.run(["chpasswd"], input=f"{user}:{pw}\n", text=True, check=True, stdout=subprocess.DEVNULL)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:   # im Zweifel kein Zugang
        sys.exit(1)
