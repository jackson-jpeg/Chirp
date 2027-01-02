#!/usr/bin/env bash
# rehearse-lane.sh A|B <out dir>: that half of the film, with its own real script, alone on its own phone, up to
# the landing. A normal single turn; files stand in for the other phone. Run A first: B uses the build A makes.
set -uo pipefail
R=$1 OUT=$2; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd); HERE=$(cd "$(dirname "$0")" && pwd)
export WALK_REHEARSE=1 WALK_MINI_DIR=/Users/sanger/agent-scratch/chirp-1/flock-$R-$(date -u +%Y%m%dT%H%M%S)
rm -f "$OUT"/held-? "$OUT"/stop "$OUT"/b-exit "$OUT"/b-go
L='https://chirpchirps.com/join/#k=3hTf0FiDRtqgq7cYCbBjVRESUDG7x6wBP7vPb1qOErY&n=Field%20day'
if [ "$R" = A ]; then lane=mac-sim-mini; set -- "touch '$WALK_MINI_DIR/ready-B'"; touch "$OUT/b-held"; echo 0 > "$OUT/b-exit"
else lane=mac-sim-mini-2; set -- "touch '$WALK_MINI_DIR/ready-A' && printf %s '$L' > '$WALK_MINI_DIR/link'"; touch "$OUT/b-go"; fi
ssh -n macmini "mkdir -p '$WALK_MINI_DIR' && $1" || exit 1
# Jon's voice, as in the film: two-flock.sh makes it there, in phone A's half.
ssh -n macmini "say -o '$WALK_MINI_DIR/jon.wav' --file-format=WAVE --data-format=LEI16@16000 'Maya! I can see the big oak. Come on over.'" || exit 1
hub-lock $lane --label "chirp film rehearsal, phone $R" --wait 10800 -- bash "$HERE/film-lane.sh" "$R" "$OUT" $$ > "$OUT/lane-$R.log" 2>&1; r=$?
scp -q "macmini:$WALK_MINI_DIR/marks-$R.txt" "macmini:$WALK_MINI_DIR/*.png" "$OUT/"; echo "phone $R exit $r $(date -u +%H:%M)"; cat "$OUT/marks-$R.txt"; exit $r
