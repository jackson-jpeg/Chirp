#!/usr/bin/env bash
# The two-newcomer walk (v2/App/UITests/TwoNewcomersWalk.swift) as ONE job holding both of the
# mini's simulator lanes (the lead, 2026-12-24): build once, then start Priya on Shared iPhone
# Pro Max A and Sam on B together. Run it only as:
#   hub-lock mac-sim-mini -- hub-lock mac-sim-mini-2 -- heavy --label chirp-two-walk -- \
#     bash scripts/walk/two-newcomers.sh <out dir on the VPS>
# Lanes first, heavy last (the lead, 2026-12-24): waiting for the simulators never holds a heavy place.
# Both lanes are held by the callers above; the nested `ios test`s run inside them.
set -euo pipefail
OUT=${1:?out dir}; mkdir -p "$OUT"
cd "$(dirname "$0")/../../v2"
export MAC_HOST=mini IOS_KEEP_RUN_DIR=/Users/sanger/agent-scratch/chirp-1/small-2
D=/Users/sanger/agent-scratch/chirp-1/walk-$(date -u +%Y%m%dT%H%M%S)
ssh -o BatchMode=yes macmini "mkdir -p '$D'"
echo "walk dir $D"
IOS_SIM_DEVICE="Shared iPhone Pro Max A" ios test chirp --build-only > "$OUT/build.log" 2>&1 || { echo "build failed"; tail -20 "$OUT/build.log"; exit 1; }
echo "built"
run() { IOS_SIM_DEVICE="Shared iPhone Pro Max $1" ios test chirp --without-building --keep-attachments \
          --only ChirpUITests/TwoNewcomersWalk --env WALK_ROLE=$1 --env WALK_DIR=$D > "$OUT/$1.log" 2>&1; }
run A & a=$!
sleep 2
run B & b=$!
ra=0; rb=0; wait $a || ra=$?; wait $b || rb=$?
echo "A exit $ra, B exit $rb"
grep -h "WALK [AB] " "$OUT/A.log" "$OUT/B.log" | sort -k3 -n > "$OUT/walk.txt" || true
exit $(( ra || rb ))
