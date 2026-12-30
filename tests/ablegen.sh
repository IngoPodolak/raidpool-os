#!/bin/bash
# Bilder und Protokolle des Testlaufs in den Zweig „testbilder-<Ziel>“ legen
d=$(mktemp -d); cp /mnt/t/*.png /mnt/t/*.txt /mnt/t/*.log "$d"/ 2>/dev/null
for f in /mnt/t/*.ppm; do [ -e "$f" ] && nice convert "$f" "$d/$(basename "$f" .ppm).png"; done
echo "$2 $GITHUB_RUN_ID $(date -Is)" > "$d/stand.txt"; { free -m; df -h /mnt; } >> "$d/stand.txt"
cd "$d" && git init -q -b "testbilder-$1" . && git add -A
git -c user.name=test -c user.email=test@example.com commit -qm "Testlauf $GITHUB_RUN_ID"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" "testbilder-$1"
rm -rf "$d"
