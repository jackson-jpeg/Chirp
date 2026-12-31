#!/usr/bin/env bash
# The flock between two simulators (v2/App/UITests/FlockWalk.swift), recorded: Maya on Shared
# iPhone Pro Max A, Jon on B. It needs both simulator places at once, so (the lead, 2026-12-31):
# only with the lead's yes for that run, never on a weekday from 13:00 to 19:00 UTC (heavy would
# hold it while it held both places), and never keeping one place while waiting for the other:
#   hub-lock mac-sim-mini --wait 1 -- hub-lock mac-sim-mini-2 --wait 1 -- \
#     heavy --label chirp-two-flock -- bash scripts/walk/two-flock.sh <out dir on the VPS>
h=$(date -u +%-H); d=$(date -u +%u)
[ "$d" -le 5 ] && [ "$h" -ge 13 ] && [ "$h" -lt 19 ] && { echo "peak hours: not now"; exit 75; }
set -euo pipefail
OUT=${1:?out dir}; mkdir -p "$OUT"
cd "$(dirname "$0")/../../v2"
export MAC_HOST=mini IOS_KEEP_RUN_DIR=/Users/sanger/agent-scratch/chirp-1/flock
D=/Users/sanger/agent-scratch/chirp-1/flock-$(date -u +%Y%m%dT%H%M%S)
ssh -o BatchMode=yes macmini "mkdir -p '$D'"
# Jon's voice: the Mac's own speech, as the microphone the mini does not have.
ssh -o BatchMode=yes macmini "say -o '$D/jon.wav' --file-format=WAVE --data-format=LEI16@16000 'Maya! I can see the big oak. Come on over.'"
echo "$D" > "$OUT/walk-dir"
IOS_SIM_DEVICE="Shared iPhone Pro Max A" ios test chirp --build-only > "$OUT/build.log" 2>&1 || { echo "build failed"; grep -E "error:" "$OUT/build.log" | sort -u | head -20; exit 1; }
echo "built"
run() { IOS_SIM_DEVICE="Shared iPhone Pro Max $1" ios test chirp --without-building --record-screen \
          --only ChirpUITests/FlockWalk --env WALK_ROLE=$1 --env WALK_DIR=$D > "$OUT/$1.log" 2>&1; }
run A & a=$!
sleep 2
run B & b=$!
ra=0; rb=0; wait $a || ra=$?; wait $b || rb=$?
echo "A exit $ra, B exit $rb"
grep -h "FLOCKWALK" "$OUT/A.log" "$OUT/B.log" | sort -k3 -n > "$OUT/walk.txt" || true
scp -q -o BatchMode=yes "macmini:$D/sounds-*.txt" "macmini:$D/voice-*.pcm" "$OUT/" || true
exit $(( ra || rb ))
