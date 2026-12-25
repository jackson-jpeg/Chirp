#!/usr/bin/env bash
# Cuts the five Find 2.1 films into one film with a title card before each.
# Usage: cut.sh <folder with the five recordings> [out.mp4]
# The recordings (707 MB, too big for git) are on the mini at
#   /Users/sanger/agent-scratch/chirp-1/walk-shots/find3/
# exported from result-20261225-200041.xcresult (FindFilmTests, all five passed).
# Needs ffmpeg with drawtext (libfreetype). Set FONT to any bold .ttf if the default is missing.
set -euo pipefail
IN=${1:?folder with the recordings}; OUT=${2:-find-2.1-films.mp4}
FONT=${FONT:-/System/Library/Fonts/Supplemental/Arial Bold.ttf}
[ -f "$FONT" ] || FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
i=0
while IFS='|' read -r f title; do
  i=$((i+1))
  ffmpeg -y -loglevel error -f lavfi -i color=c=0xFFC531:s=540x1174:r=30:d=2 \
    -vf "drawtext=fontfile='$FONT':text='$title':fontcolor=0x14233F:fontsize=26:x=(w-tw)/2:y=(h-th)/2" \
    -c:v libx264 -pix_fmt yuv420p -crf 30 "$T/t$i.mp4"
  ffmpeg -y -loglevel error -i "$IN/$f.mp4" -an \
    -vf "scale=540:1174:force_original_aspect_ratio=decrease,pad=540:1174:(ow-iw)/2:(oh-ih)/2:white,fps=30" \
    -c:v libx264 -pix_fmt yuv420p -crf 30 -preset veryfast "$T/f$i.mp4"
  printf "file '%s'\nfile '%s'\n" "$T/t$i.mp4" "$T/f$i.mp4" >> "$T/list.txt"
done <<'LIST'
28ACFB69-BA05-4BBD-85B7-B9E34D135B13|1. Ask, accept, follow, land
5A9EA307-2177-4E2B-9812-2C8E8186A4E5|2. Near or far
8C094997-2A0F-470F-A8D7-E1B47AB3C612|3. The refusal
B9C63486-38B0-4999-B703-FC9A628F79C6|4. Three on one line, friend behind you
A16513ED-E6BB-4051-B847-B1C78946B221|5. Lost line, pocket, face down
LIST
ffmpeg -y -loglevel error -f concat -safe 0 -i "$T/list.txt" -c copy "$OUT"
echo "wrote $OUT"
