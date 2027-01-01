#!/usr/bin/env python3
"""RAIDPool-Player. Zuerst das eigene Programm (programme/), sonst als Reserve mpv mit eigener Bedienung."""
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

HOME = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os"
OWN = Path(__file__).resolve().parent.parent / "raidpool-programm"
UI = Path(__file__).resolve().parent.parent / "player"


def command(files, conf=None):
    if not shutil.which("mpv"):
        return ["vlc", *files]
    seen = HOME / "player"   # wo man aufgehört hat
    return ["mpv", "--no-config", *([f"--include={conf}"] if conf else []), f"--script={UI}", "--osc=no", "--osd-bar=no", "--no-border", "--input-default-bindings=no",
            "--force-window=immediate", "--autofit=78%", "--hwdec=auto-safe", "--wayland-app-id=raidpool-player", "--x11-name=raidpool-player", "--title=${media-title}",
            "--alang=de,ger,deu", "--slang=de,ger,deu", "--subs-with-matching-audio=no", "--cache=yes", "--demuxer-max-bytes=300MiB",
            "--save-position-on-quit", f"--watch-later-directory={seen}", "--watch-later-options=start,aid,sid", "--really-quiet", "--", *files]


def native(files, conf=None, liste=None):
    """Startet der eigene Player nicht (fehlende Bausteine, Treiber), übernimmt sofort die Reserve."""
    if not OWN.exists():
        return False
    (HOME / "player").mkdir(parents=True, exist_ok=True)
    t = time.monotonic()
    r = subprocess.run([str(OWN), "player", *([f"--conf={conf}"] if conf else []), *([f"--liste={liste}"] if liste else []), *files[:1]], env={"QT_QPA_PLATFORM": "wayland;xcb", **os.environ}).returncode
    return r == 0 or time.monotonic() - t > 15   # wer schon länger lief, hat funktioniert


if __name__ == "__main__":
    a = sys.argv[1:]
    c = a.pop(0)[7:] if a and a[0].startswith("--conf=") else None
    n = a.pop(0)[8:] if a and a[0].startswith("--liste=") else None
    if not native(a, c, n):
        cmd = command(a, c)
        os.execvp(cmd[0], cmd)
