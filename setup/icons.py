#!/usr/bin/env python3
"""Sammelt die gebrauchten Symbole aus der Sammlung der Startseite (Material Design Icons) in setup/web/icons.json."""
import gzip, json, re, sys  # noqa: E401
from pathlib import Path
here = Path(__file__).parent
every = json.loads(gzip.decompress(Path(sys.argv[1]).read_bytes()))
cat = json.loads((here / "catalog.json").read_text())
want = {x["i"] for k in ("desktop", "server", "remote") for x in cat[k] if "i" in x}
want |= {n for n in re.findall(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)*", (here / "web/setup.js").read_text()) if n in every and re.search(rf'"{n}"', (here / "web/setup.js").read_text())}
miss = sorted(x["i"] for k in ("desktop", "server", "remote") for x in cat[k] if "i" in x and x["i"] not in every)
if miss:
    sys.exit("Unbekannte Symbole: " + ", ".join(miss))
(here / "web/icons.json").write_text(json.dumps({n: every[n] for n in sorted(want)}))
print(len(want), "Symbole")
