"""Programme aus der Oberfläche starten. Der Dienst läuft schon vor dem Bildschirm, deshalb wird die Umgebung bei jedem Start frisch geholt.
Jedes Programm bekommt einen eigenen Bereich und bleibt offen, wenn sich die Startseite nach einem Update neu startet."""
import os
import subprocess

KEEP = ("DISPLAY", "WAYLAND_DISPLAY", "XAUTHORITY", "DESKTOP_SESSION", "SSH_AUTH_SOCK", "GNOME_SETUP_DISPLAY", "LANG")


def env():
    e = dict(os.environ)
    try:
        out = subprocess.run(["systemctl", "--user", "show-environment"], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        out = ""
    for x in out.splitlines():
        k, _, v = x.partition("=")
        if (k in KEEP or k.startswith("XDG_")) and not v.startswith("$'"):
            e[k] = v
    return e


def start(*cmd):
    e = env()
    if e.get("INVOCATION_ID"):   # läuft als Dienst
        cmd = ("systemd-run", "--user", "--scope", "--collect", "--quiet", *cmd)
    for k in ("INVOCATION_ID", "JOURNAL_STREAM", "SYSTEMD_EXEC_PID"):
        e.pop(k, None)
    subprocess.Popen(cmd, env=e, stdin=subprocess.DEVNULL, start_new_session=True)
