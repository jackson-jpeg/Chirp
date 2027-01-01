#!/usr/bin/env bash
# One phone's place for film-both.sh: runs inside hub-lock, ends its own work when told to, and only then
# lets hub-lock give the place back.      film-lane.sh A|B <out dir> <pid of film-both.sh>
set -uo pipefail
R=$1 OUT=$2 up=$3; HERE=$(cd "$(dirname "$0")" && pwd)
# Both halves need the same two: which Mac, and our own folder on it.
export MAC_HOST=mini IOS_KEEP_RUN_DIR=/Users/sanger/agent-scratch/chirp-1/flock
over() { [ -e "$OUT/stop" ] || ! kill -0 "$up" 2>/dev/null; }
over && exit 1
touch "$OUT/held-$R"; echo "place $R ours $(date -u +%H:%M:%S)"
if [ "$R" = A ]; then set -- "$HERE/two-flock.sh" "$OUT"; else set -- "$HERE/two-flock-b.sh" "$OUT" "$WALK_MINI_DIR"; fi
timeout -k 75 7200 bash "$@" & w=$!          # its own process group: a TERM reaches all of it
told=""
while kill -0 $w 2>/dev/null; do
  if [ -z "$told" ] && over; then told=1; touch "$OUT/stop"; kill -TERM $w 2>/dev/null; fi
  sleep 1
done
r=0; wait $w || r=$?
[ "$R" = B ] && echo $r > "$OUT/b-exit"
echo "place $R done, exit $r, $(date -u +%H:%M:%S)"; exit $r
