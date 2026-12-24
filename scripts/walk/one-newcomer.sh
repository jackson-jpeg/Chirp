#!/usr/bin/env bash
# One newcomer alone (the lead, 2026-12-24): one simulator lane on the mini, taken first (either
# lane), heavy's place only once it is held. Run from the checkout to walk (main or a worktree):
#   bash scripts/walk/one-newcomer.sh <out dir>
set -euo pipefail
OUT=$1; mkdir -p "$OUT"; cd "$(dirname "$0")/../../v2"
export MAC_HOST=mini IOS_KEEP_RUN_DIR=${IOS_KEEP_RUN_DIR:-/Users/sanger/agent-scratch/chirp-1/small-2} HUB_LOCK_SIM_PAIR=1
hub-lock mac-sim --label "chirp one newcomer $(git rev-parse --short HEAD)" -- \
  heavy --label chirp-one-newcomer -- \
  ios test chirp --keep-attachments --only ChirpUITests/TwoNewcomersWalk/testOneNewcomerAlone --env WALK_SOLO=1 ${WALK_EXTRA_ENV:-} \
  > "$OUT/run.log" 2>&1 || echo "ios test exit $?" >> "$OUT/run.log"
grep -h "WALK S " "$OUT/run.log" > "$OUT/walk.txt" || true
