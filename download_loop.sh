#!/bin/bash
# Download loop for the King's Maui sermon podcast feed.
# YouTube's player API is intermittently bot-blocked from this machine, so
# this runs repeated passes over the candidate list, downloading whatever
# gets through each time, and regenerates + pushes the feed after each pass.
# Usage: bash download_loop.sh [passes]  (default 12)
set -u
cd "$HOME/workspace/kings-maui-podcast" || exit 1
YTDLP="$HOME/workspace/bin/yt-dlp"
PASSES="${1:-12}"
mkdir -p episodes

for p in $(seq 1 "$PASSES"); do
  echo "=== pass $p $(date +%H:%M) ==="
  while read -r id; do
    [ -n "$id" ] || continue
    # Skip if the MP3 already exists.
    if ls episodes/*-"$id".mp3 >/dev/null 2>&1; then continue; fi
    echo "trying $id"
    "$YTDLP" -x --audio-format mp3 --audio-quality 48K --no-playlist \
      --ignore-errors --write-info-json \
      --retries 5 --retry-sleep 10 --sleep-interval 3 --max-sleep-interval 10 \
      -o "episodes/%(upload_date)s-%(id)s.%(ext)s" \
      "https://www.youtube.com/watch?v=$id" 2>&1 | tail -1
  done < candidates.txt

  # Rebuild meta.jsonl from the info.json files of successful downloads.
  python3 - <<'EOF'
import json, os, glob
rows = []
for f in glob.glob("episodes/*.info.json"):
    try:
        d = json.load(open(f))
    except Exception:
        continue
    if isinstance(d, dict) and d.get("id"):
        rows.append(d)
rows.sort(key=lambda d: d.get("upload_date") or "", reverse=True)
with open("meta.jsonl", "w") as out:
    for d in rows:
        out.write(json.dumps(d) + "\n")
print(f"meta.jsonl: {len(rows)} entries")
EOF

  python3 generate_feed.py
  rm -f episodes/*.webm
  echo "mp3 count: $(ls episodes/*.mp3 2>/dev/null | wc -l)"

  # Publish if this is a git repo with a remote.
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1 && git remote get-url origin >/dev/null 2>&1; then
    git add -A
    if git diff --cached --quiet; then
      echo "no changes to publish"
    else
      git commit -m "Update feed $(date +%F) pass $p" >/dev/null
      git push origin HEAD 2>&1 | tail -1
    fi
  else
    echo "not a git repo yet; feed generated locally only"
  fi

  # Stop early if every candidate has an MP3.
  missing=0
  while read -r id; do
    [ -n "$id" ] || continue
    ls episodes/*-"$id".mp3 >/dev/null 2>&1 || missing=$((missing + 1))
  done < candidates.txt
  echo "missing: $missing"
  if [ "$missing" -eq 0 ]; then echo "ALL DOWNLOADED"; break; fi
  sleep 60
done
echo "=== download loop done ==="
ls episodes/
du -sh episodes/ 2>/dev/null
