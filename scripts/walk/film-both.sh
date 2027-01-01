#!/usr/bin/env bash
# The two-phone film: waits in both lines at once, at ship priority, and takes whichever place comes first.
#   film-both.sh <out dir on the VPS>
# No second place within 15 minutes: the first one goes back. 19 minutes after both are ours it is ended, so
# everything is saved and given back within 20. Stopping this script gives back whatever it holds or waits for.
# The mini only with the lead's yes for that run.
set -uo pipefail
OUT=${1:?out dir}; mkdir -p "$OUT"; OUT=$(cd "$OUT" && pwd); HERE=$(cd "$(dirname "$0")" && pwd)
read -r LA LB <<<"${WALK_LANES:-mac-sim-mini mac-sim-mini-2}"   # tests name stand-in locks
ALONE=${WALK_ALONE_S:-900} BOTH=${WALK_BOTH_S:-1140} LINE=${WALK_LINE_S:-10800} GRACE=${WALK_GRACE_S:-240}
export WALK_MINI_DIR=/Users/sanger/agent-scratch/chirp-1/flock-$(date -u +%Y%m%dT%H%M%S)
rm -f "$OUT"/held-? "$OUT"/b-held "$OUT"/b-go "$OUT"/b-exit "$OUT"/stop
lane() { setsid hub-lock "$1" --priority ship --label "chirp two-phone film $2" --wait "$LINE" -- \
  bash "$HERE/film-lane.sh" "$2" "$OUT" $$ > "$OUT/lane-$2.log" 2>&1 & }
lane "$LA" A; a=$!; lane "$LB" B; b=$!
# Killed outright, this script cannot leave a line it waits in: a guard does it then.
guard() { setsid bash -c 'while kill -0 $1 2>/dev/null && kill -0 $2 2>/dev/null; do sleep 1; done
  kill -0 $1 2>/dev/null || [ -e "$3" ] || kill -TERM $2 2>/dev/null' guard $$ "$1" "$OUT/held-$2" >/dev/null 2>&1 & }
guard $a A; guard $b B
up() { kill -0 "$1" 2>/dev/null; }
end() { # a place we hold ends its own work first; a line we only wait in is left at once
  [ -e "$OUT/stop" ] || { echo "ending: $1 ($(date -u +%H:%M:%S))"; touch "$OUT/stop"; }
  [ -e "$OUT/held-A" ] || kill -TERM $a 2>/dev/null
  [ -e "$OUT/held-B" ] || kill -TERM $b 2>/dev/null
}
trap 'end "told to stop"' TERM INT HUP
one="" both="" gone=""
while up $a || up $b; do
  if [ ! -e "$OUT/stop" ]; then
    if [ -e "$OUT/held-A" ] && [ -e "$OUT/held-B" ]; then
      [ -n "$both" ] || { both=$SECONDS; echo "both places ours $(date -u +%H:%M:%S)"; }
      [ $((SECONDS - both)) -lt "$BOTH" ] || end "the time with both places is up"
      if ! { up $a && up $b; }; then gone=${gone:-$SECONDS}; [ $((SECONDS - gone)) -lt "$GRACE" ] || end "the other half is long gone"; fi
    elif [ -e "$OUT/held-A" ] || [ -e "$OUT/held-B" ]; then
      [ -n "$one" ] || { one=$SECONDS; echo "first place ours $(date -u +%H:%M:%S)"; }
      [ $((SECONDS - one)) -lt "$ALONE" ] || end "the second place did not come"
    fi
    [ -n "$both" ] || { up $a && up $b; } || [ -e "$OUT/held-A" -a -e "$OUT/held-B" ] || end "one line ended without a place"
  fi
  sleep 1
done
ra=0; rb=0; wait $a || ra=$?; wait $b || rb=$?
echo "phone A exit $ra, phone B exit $rb, both places given back $(date -u +%H:%M:%S)"
exit $(( ra || rb ))
