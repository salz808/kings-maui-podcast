#!/bin/bash
# Weekly updater for the King's Maui sermon podcast feed.
# Refreshes the channel videos list, adds new sermon/service IDs to
# candidates.txt (worship-only sets, performances, recaps, and conference
# videos are excluded by title), then runs download passes and republishes.
set -u
cd "$HOME/workspace/kings-maui-podcast" || exit 1
YTDLP="$HOME/workspace/bin/yt-dlp"
echo "=== update $(date -u +%FT%TZ) ==="

"$YTDLP" --flat-playlist --print "%(id)s | %(title)s" --playlist-end 40 \
  "https://www.youtube.com/channel/UCLmPL-w99iKtzcx9DX5MDDA/videos" 2>/dev/null > ids_latest.txt || true

python3 - <<'EOF'
import re
exclude = re.compile(r'worship set|worship\s*\||choir|dance team|recap|conference', re.I)
have = {l.strip() for l in open('candidates.txt') if l.strip()}
new = []
try:
    lines = open('ids_latest.txt').read().splitlines()
except FileNotFoundError:
    lines = []
for line in lines:
    if ' | ' not in line:
        continue
    vid, title = line.strip().split(' | ', 1)
    if exclude.search(title):
        continue
    if vid not in have:
        new.append(vid)
        have.add(vid)
if new:
    with open('candidates.txt', 'a') as f:
        for v in new:
            f.write(v + '\n')
print(f"new candidates: {len(new)}")
EOF

bash download_loop.sh 3
echo "=== done ==="
