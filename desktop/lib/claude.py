"""Claude auf dem Laptop: ob es installiert ist und ob es hier nachsehen darf."""
import json
import os
from pathlib import Path

CONF = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
ON, APP = CONF / "raidpool-os/claude", CONF / "Claude/claude_desktop_config.json"
NAME, JOB = "RAIDPool OS", Path("/run/raidpool-add-claude.json")
MCP = {"command": "/usr/bin/python3", "args": ["/usr/lib/raidpool-os/lib/mcp.py"]}


def desktop():
    return next((p for p in Path("/usr/share/applications").glob("*.desktop") if p.stem.lower() in ("claude-desktop", "claude", "com.anthropic.claude", "com.anthropic.claude-desktop")), None)


def state():
    try:
        job = json.loads(JOB.read_text()).get("state", "")
    except (OSError, ValueError):
        job = ""
    d = desktop()
    return {"have": bool(d), "app": d.name if d else "", "job": "" if d else job, "look": ON.exists()}


def look(on):
    """Zugang ein- oder ausschalten. Andere Einträge in den Einstellungen von Claude bleiben unberührt."""
    try:
        d = json.loads(APP.read_text())
    except FileNotFoundError:
        d = {}
    except ValueError:
        raise ValueError("Die Einstellungsdatei von Claude ist beschädigt. Ich ändere sie nicht") from None
    if not isinstance(d, dict) or not isinstance(d.setdefault("mcpServers", {}), dict):
        raise ValueError("Die Einstellungsdatei von Claude hat einen unbekannten Aufbau")
    if on:
        d["mcpServers"][NAME] = MCP
    else:
        ON.unlink(missing_ok=True)   # wirkt sofort, auch wenn Claude noch läuft
        d["mcpServers"].pop(NAME, None)
    if on or APP.exists():
        APP.parent.mkdir(parents=True, exist_ok=True)
        tmp = APP.with_suffix(".raidpool")
        tmp.write_text(json.dumps(d, ensure_ascii=False, indent=2))
        tmp.chmod(0o600)
        tmp.replace(APP)
    if on:
        ON.parent.mkdir(parents=True, exist_ok=True)
        ON.touch(0o600)
