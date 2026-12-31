#!/usr/bin/env python3
"""RAIDPool-Player: mpv mit eigener Bedienung. Spielt jedes Format, wenn möglich mit der Grafikeinheit, in einem eigenen Fenster."""
import os
import shutil
import sys
from pathlib import Path

HOME = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "raidpool-os"
UI = Path(__file__).resolve().parent.parent / "player"


def command(files, conf=None):
    if not shutil.which("mpv"):
        return ["vlc", *files]
    seen = HOME / "player"   # wo man aufgehört hat
    return ["mpv", "--no-config", *([f"--include={conf}"] if conf else []), f"--script={UI}", "--osc=no", "--osd-bar=no", "--no-border", "--input-default-bindings=no",
            "--force-window=immediate", "--autofit=78%", "--hwdec=auto-safe", "--wayland-app-id=raidpool-player", "--x11-name=raidpool-player", "--title=${media-title}",
            "--alang=de,ger,deu", "--slang=de,ger,deu", "--subs-with-matching-audio=no", "--cache=yes", "--demuxer-max-bytes=300MiB",
            "--save-position-on-quit", f"--watch-later-directory={seen}", "--watch-later-options=start,aid,sid", "--really-quiet", "--", *files]


if __name__ == "__main__":
    a = sys.argv[1:]
    c = a.pop(0)[7:] if a and a[0].startswith("--conf=") else None
    cmd = command(a, c)
    os.execvp(cmd[0], cmd)
