#!/usr/bin/env bash
# The flock between two simulators (v2/App/UITests/FlockWalk.swift), recorded: Maya on Shared
# iPhone Pro Max A, Jon on B. It needs both simulator places on the mini, so only with the lead's
# yes for that run, and never on a weekday from 12:00 to 19:00 UTC.
# Each half runs inside its own place, because hub-lock tells `ios` which one phone that place owns:
# this script runs in place 1 (A), and starts two-flock-b.sh in place 2 (B) itself. Start it with:
#   hub-lock mac-sim-mini --priority ship --label "chirp two-phone film" --wait 1200 -- \
#     bash scripts/walk/two-flock.sh <out dir on the VPS>
# One run, no retry. Both places are given back together.
h=$(date -u +%-H); d=$(date -u +%u)
[ -z "${WALK_ANY_HOUR:-}" ] && [ "$d" -le 5 ] && [ "$h" -ge 12 ] && [ "$h" -lt 19 ] && { echo "peak hours: not now"; exit 75; }
set -uo pipefail
OUT=${1:?out dir}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd); cd "$HERE/../../v2" || exit 1
export MAC_HOST=mini IOS_KEEP_RUN_DIR=/Users/sanger/agent-scratch/chirp-1/flock
D=/Users/sanger/agent-scratch/chirp-1/flock-$(date -u +%Y%m%dT%H%M%S)
rm -f "$OUT"/b-held "$OUT"/b-go "$OUT"/stop
b=""
keep() { # what each stage left on the mini, copied here also when the walk breaks or is told to end
  timeout 60 scp -q -o BatchMode=yes "macmini:$D/sounds-*.txt" "macmini:$D/marks-*.txt" "macmini:$D/*.png" "$OUT/" || true
  timeout 20 scp -q -o BatchMode=yes "macmini:$D/voice-*.pcm" "$OUT/" 2>/dev/null || true
  grep -h "FLOCKWALK" "$OUT"/marks-*.txt 2>/dev/null | sort -k3 -n > "$OUT/walk.txt" || true
}
stop() { # tell B's half to end, wait for it, so nothing of ours stays in place 2's line
  echo "stopped: $1"; touch "$OUT/stop"
  keep   # first: told to end, there are only seconds left
  [ -n "$b" ] && { [ -e "$OUT/b-held" ] || kill "$b" 2>/dev/null; wait "$b" 2>/dev/null; }
  exit 1
}
trap 'stop "told to end"' TERM INT
# B's half first: it takes place 2, says so (b-held) and waits for b-go.
hub-lock mac-sim-mini-2 --priority ship --label "chirp two-phone film" --wait 1200 -- \
  bash "$HERE/two-flock-b.sh" "$OUT" "$D" > "$OUT/b-run.log" 2>&1 & b=$!
ssh -n -o BatchMode=yes macmini "mkdir -p '$D'" || stop "no folder on the mini"
# Jon's voice: the Mac's own speech, as the microphone the mini does not have.
ssh -n -o BatchMode=yes macmini "say -o '$D/jon.wav' --file-format=WAVE --data-format=LEI16@16000 'Maya! I can see the big oak. Come on over.'" || stop "no voice for Jon"
echo "$D" > "$OUT/walk-dir"
IOS_SIM_DEVICE="Shared iPhone Pro Max A" ios test chirp --build-only > "$OUT/build.log" 2>&1 \
  || { grep -hE "error:|ios:|✗" "$OUT/build.log" | sort -u | head -20; stop "build failed"; }
echo "built $(date -u +%H:%M:%S)"
until [ -e "$OUT/b-held" ]; do kill -0 "$b" 2>/dev/null || stop "place 2 never came"; sleep 2; done
echo "both places held $(date -u +%H:%M:%S)"
IOS_SIM_DEVICE="Shared iPhone Pro Max A" ios test chirp --without-building --record-screen \
  --only ChirpUITests/FlockWalk --env WALK_ROLE=A --env WALK_DIR="$D" > "$OUT/A.log" 2>&1 & a=$!
# `ios` rewrites the shared .xctestrun before a run, so B starts once A's test is really running.
t=0
until ssh -n -o BatchMode=yes macmini "test -e '$D/ready-A'"; do
  kill -0 "$a" 2>/dev/null || stop "phone A's half ended early"
  t=$((t + 3)); [ $t -lt 600 ] || { kill "$a" 2>/dev/null; stop "phone A's test never started"; }
  sleep "${WALK_POLL:-3}"
done
touch "$OUT/b-go"
ra=0; rb=0; wait "$a" || ra=$?; wait "$b" || rb=$?
echo "A exit $ra, B exit $rb at $(date -u +%H:%M:%S)"
keep
exit $(( ra || rb ))
