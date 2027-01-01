#!/usr/bin/env bash
# Phone B's half of two-flock.sh. Runs inside mac-sim-mini-2; started only by film-both.sh.
set -uo pipefail
OUT=${1:?}; D=${2:?}; cd "$(dirname "$0")/../../v2" || exit 1
touch "$OUT/b-held"
until [ -e "$OUT/b-go" ]; do
  [ -e "$OUT/stop" ] && { echo "told to stop"; exit 1; }
  sleep 1
done
IOS_SIM_DEVICE="Shared iPhone Pro Max B" ios test chirp --without-building --record-screen \
  --only ChirpUITests/FlockWalk ${WALK_REHEARSE:+--env WALK_REHEARSE=1} --env WALK_ROLE=B --env WALK_DIR="$D" > "$OUT/B.log" 2>&1; r=$?
# Ended before its test could say so itself: tell Maya's half, which otherwise waits for a phone that never comes.
[ $r = 0 ] || timeout 20 ssh -n -o BatchMode=yes macmini "touch '$D/broke-B'"
exit $r
