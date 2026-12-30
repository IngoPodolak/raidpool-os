"""Startseite mit nachgestelltem Gerät, nur für Bilder und Klicktests."""
import asyncio, json, os, sys, tempfile  # noqa: E401
from pathlib import Path
os.environ["XDG_DATA_HOME"] = tempfile.mkdtemp()
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "desktop/lib"))
import osserver as o  # noqa: E402
A = [("Google Chrome", "Network", "google-chrome", "#5aa2ff"), ("VLC", "AudioVideo", "vlc", "#ff8a3c"), ("ArtCraft", "Graphics", "palette", "#ff7eb0"), ("LibreOffice Writer", "Office", "file-document-outline", "#5aa2ff"), ("LibreOffice Calc", "Office", "table-large", "#5fd08a"), ("Netflix", "AudioVideo", "netflix", "#f0605e"), ("YouTube", "AudioVideo", "youtube", "#f0605e"), ("RAIDPool Dateien", "Utility", "folder", "#ffb060"), ("Rechner", "Utility", "calculator", "#a98bff"), ("Steam", "Game", "steam", "#8d919b"), ("Spotify", "AudioVideo", "spotify", "#5fd08a"), ("Terminal", "System", "console", "#5a6274")]
CALLS = []


class Fake(o.Desk):
    def apps(self): return [{"id": n, "n": n, "s": "", "k": k, "i": i, "c": c} for n, k, i, c in A]  # noqa: E704
    def icon(self, i): return None  # noqa: E704
    def launch(self, i): CALLS.append(["launch", i])  # noqa: E704
    def shell(self, m, a=None):
        if m != "List": CALLS.append([m, a])  # noqa: E701
        return [json.dumps([{"id": 11, "title": "Bericht – Writer", "app": "LibreOffice Writer", "name": "LibreOffice Writer", "active": True, "min": False}, {"id": 12, "title": "Neuer Tab", "app": "Google Chrome", "name": "Chrome", "active": False, "min": True}])]


async def state(): return {"battery": 82, "charging": False, "net": {"kind": "wifi", "name": "Zuhause"}, "volume": 45, "mute": False}  # noqa: E704
o.Desk, o.state = Fake, state


class S(o.OsStart):
    async def os(self, q, path):
        if path == "vm" and q.method == "GET":
            return o.web.json_response({"state": "load", "pct": 37})
        if path == "calls":
            return o.web.json_response(CALLS)
        return await super().os(q, path)


s = S()
print(s.key, flush=True)
asyncio.run(s.run())
