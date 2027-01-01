#!/usr/bin/env python3
"""Öffnet den Schlüsselbund (gespeicherte Passwörter von Chrome, WLAN …) nach einer Anmeldung mit Gesicht oder Finger.

Er ist mit dem Passwort des Benutzers verschlossen, und das kennt bei Gesicht und Finger niemand. Darum wird es nach einer Anmeldung mit
Passwort versiegelt abgelegt: lesbar nur für root auf genau diesem Gerät (TPM, sonst der Schlüssel des Systems). Ohne eingerichtetes
Gesicht oder einen Finger wird nichts abgelegt und Altes gelöscht.
Aufruf nur durch pam_raidpool.so als root: schluessel.py angemeldet|entsperrt <Benutzer>, das getippte Passwort kommt über die Eingabe."""
import os
import pwd
import socket
import struct
import subprocess
import sys
import time
from pathlib import Path

ORT = Path("/var/lib/raidpool-os/schluessel")
GESICHT, FINGER = Path("/var/lib/raidpool-os/face"), Path("/var/lib/fprint")
LAUF = Path("/run/user")


def rede(weg, pw):
    """Dem Schlüsselbund das Passwort sagen wie pam_gnome_keyring: 0 heißt offen."""
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(8)
        s.connect(str(weg))
        s.sendall(b"\0")
        s.sendall(struct.pack(">III", 12 + len(pw), 1, len(pw)) + pw)
        d = b""
        while len(d) < 8:
            x = s.recv(8 - len(d))
            if not x:
                return 2
            d += x
    return struct.unpack(">II", d)[1]


def oeffne(u, pw, warte):
    """Der Schlüsselbund spricht nur mit seinem Besitzer, also kurz in dessen Rolle."""
    weg = LAUF / str(u.pw_uid) / "keyring/control"
    bis = time.monotonic() + warte
    while not weg.exists():
        if time.monotonic() >= bis:
            return False
        time.sleep(.05)
    k = os.fork()
    if not k:
        r = 1
        try:
            os.setgroups([])
            os.setgid(u.pw_gid)
            os.setuid(u.pw_uid)
            r = rede(weg, pw)
        finally:
            os._exit(min(r, 9))
    return os.waitpid(k, 0)[1] == 0


def creds(was, name, daten):
    r = subprocess.run(["systemd-creds", was, f"--name=raidpool-{name}", "-", "-"], input=daten, capture_output=True, timeout=20, check=False)
    return r.stdout if r.returncode == 0 else b""


def lies(name):
    try:
        return creds("decrypt", name, (ORT / name).read_bytes())
    except OSError:
        return b""


def lege(name, pw):
    c = creds("encrypt", name, pw)
    if not c:
        return
    ORT.mkdir(mode=0o700, parents=True, exist_ok=True)
    f = ORT / f".{name}.neu"
    fd = os.open(f, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as h:
        h.write(c)
    f.replace(ORT / name)


def ohne_passwort(name):
    """Hat dieser Benutzer ein Gesicht oder einen Finger eingerichtet?"""
    d = FINGER / name
    return (GESICHT / f"{name}.json").exists() or d.is_dir() and any(x.is_file() for x in d.rglob("*"))


def los(wann, name, pw):
    u = pwd.getpwnam(name)
    if u.pw_uid < 1000 or "/" in name:
        return
    bereit = ohne_passwort(name)
    if not bereit:
        (ORT / name).unlink(missing_ok=True)
    offen = bool(pw) and oeffne(u, pw, 4 if wann == "angemeldet" else 0)
    if offen and bereit:
        if not os.fork():   # Versiegeln dauert, die Anmeldung wartet nicht darauf
            os.setsid()
            n = os.open(os.devnull, os.O_RDWR)
            for i in range(3):
                os.dup2(n, i)
            if lies(name) != pw:
                lege(name, pw)
            os._exit(0)
    elif not offen and bereit and wann == "angemeldet" and (alt := lies(name)):
        # Auch wer sich mit dem Passwort von Home Assistant anmeldet, landet hier: Der Schlüsselbund kennt nur das des Laptops
        oeffne(u, alt, 4)


if __name__ == "__main__":
    try:
        los(sys.argv[1], sys.argv[2], sys.stdin.buffer.read(4096))
    except Exception as x:   # die Anmeldung darf daran nie hängen
        print("Schlüsselbund:", type(x).__name__, file=sys.stderr)
