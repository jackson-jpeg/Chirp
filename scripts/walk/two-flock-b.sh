#!/usr/bin/env bash
# Phone B's half of two-flock.sh. Runs inside mac-sim-mini-2; started only by two-flock.sh.
set -uo pipefail
OUT=${1:?}; D=${2:?}; cd "$(dirname "$0")/../../v2" || exit 1
touch "$OUT/b-held"
up=$PPID
until [ -e "$OUT/b-go" ]; do
  [ -e "$OUT/stop" ] && { echo "told to stop"; exit 1; }
  kill -0 "$up" 2>/dev/null || exit 1
  sleep 1
done
IOS_SIM_DEVICE="Shared iPhone Pro Max B" ios test chirp --without-building --record-screen \
  --only ChirpUITests/FlockWalk --env WALK_ROLE=B --env WALK_DIR="$D" > "$OUT/B.log" 2>&1
