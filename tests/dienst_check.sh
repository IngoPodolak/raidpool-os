#!/bin/sh
# Startet den Dienst so, wie er auf dem Laptop läuft: aus dem fertig gebauten Paket, über seinen echten Einstieg.
# Aufruf: tests/dienst_check.sh <raidpool_start/app>
set -e
A=$(realpath "$1"); cd "$(dirname "$0")/.."; T=$(mktemp -d); trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
sh desktop/build-deb.sh "$A" "$T/deb" >/dev/null 2>&1; dpkg-deb -x "$T"/deb/*.deb "$T/root"; mkdir -m 700 "$T/run" "$T/home"
echo '{"ha": "https://ha.example.com"}' > "$T/config.json"
env -u RPS_PORT -u RPS_INFO_PORT PYTHONUSERBASE="${PYTHONUSERBASE:-$HOME/.local}" HOME="$T/home" XDG_DATA_HOME="$T/home/data" XDG_RUNTIME_DIR="$T/run" RPOS_CONFIG="$T/config.json" RPOS_START="$T/root/usr/lib/raidpool-os/start" python3 "$T/root/usr/lib/raidpool-os/lib/osserver.py" >"$T/log" 2>&1 & P=$!
n=0; while [ $n -lt 40 ]; do n=$((n+1)); sleep .5; curl -sf -o "$T/seite" http://localhost:8790/ && break; done
sleep 6
if kill -0 $P 2>/dev/null && grep -q 'js/os.js' "$T/seite" 2>/dev/null; then echo "ok   Dienst läuft und liefert die Startseite"; else echo "FEHL Dienst startet nicht"; tail -5 "$T/log"; exit 1; fi
K=$(cat "$T/home/data/raidpool-os/key")
[ "$(curl -s -o /dev/null -w '%{http_code}' -b "rpos=$K" http://localhost:8790/x/os/state)" = 200 ] && echo "ok   Laptop-Teil antwortet" || { echo "FEHL Laptop-Teil"; exit 1; }
J=$(sed -n 's/.*server.PORT + \([0-9]*\).*/\1/p' desktop/lib/osserver.py); [ "$(curl -s -o /dev/null -w '%{http_code}' http://localhost:$((8790+J))/)" = 403 ] && echo "ok   JDownloader-Vermittler läuft daneben" || { echo "FEHL Vermittler"; exit 1; }
