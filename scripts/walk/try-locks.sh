#!/usr/bin/env bash
# film-both.sh on stand-in locks, with stand-ins for ios, ssh and scp. Touches no Mac and no real lock.
set -uo pipefail
W=/root/scratch/chirp/wt-flock/scripts/walk; T=$(mktemp -d /root/scratch/chirp/try.XXXX); mkdir $T/bin
printf '#!/bin/bash\n[ "$MAC_HOST" = mini ] && [ -n "$IOS_KEEP_RUN_DIR" ] || exit 1\ncase "$*" in *build-only*) sleep 1;; *ROLE=A*) touch %s/$CASE-ready; sleep $RUN;; *) sleep $RUN;; esac\n' $T > $T/bin/ios
printf '#!/bin/bash\ncase "$*" in *"test -e"*) [ -e %s/$CASE-ready ];; esac\n' $T > $T/bin/ssh
printf '#!/bin/bash\nexit 0\n' > $T/bin/scp; chmod +x $T/bin/*
one() { # name; who blocks which lanes; what to do; expected text
  ( export CASE=$1 HUB_LOCK_DIR=$T/$1 HUB_LOCK_POLL_S=1 HUB_LOCK_NAMES="" PATH=$T/bin:$PATH WALK_LANES="try-1 try-2" WALK_ANY_HOUR=1 WALK_POLL=1 RUN=${5:-3}
    export WALK_ALONE_S=5 WALK_BOTH_S=${6:-60} WALK_GRACE_S=5; O=$T/$1-out; mkdir -p $O $HUB_LOCK_DIR; bl=""
    for n in $2; do hub-lock try-$n --label block --priority normal -- sleep 300 & bl="$bl $!"; done; sleep 2
    bash $W/film-both.sh $O > $O/run.log 2>&1 & f=$!
    case $3 in none) ;; TERM|KILL) sleep ${7:-5}; kill -$3 $f;; esac
    wait $f; r=$?; sleep 3
    left=$(hub-lock status | grep -c "chirp two-phone film"); procs=$(pgrep -fc "$O")
    for p in $bl; do pkill -TERM -P $p; done; sleep 2
    free=$(hub-lock status | grep -cE "^try-[12]: free$"); say=$(grep -c "$4" $O/run.log)
    [ $left = 0 ] && [ $procs = 0 ] && [ $free = 2 ] && { [ $say -ge 1 ] || [ $3 = KILL ]; } && v=ok || v=BAD
    echo "$v  $1: exit $r, our places left $left, our processes left $procs, locks free $free of 2" ) 2>/dev/null
}
one good ""  none "phone A exit 0, phone B exit 0" &
one second-never-comes "2" none "second place did not come" &
one first-never-comes "1" none "second place did not come" &
one stopped-waiting "1 2" TERM "told to stop" &
one stopped-holding-A "2" TERM "told to stop" 3 60 4 &
one stopped-holding-B "1" TERM "told to stop" 3 60 4 &
one stopped-filming "" TERM "told to stop" 100 60 8 &
one time-is-up "" none "time with both places is up" 100 6 &
one killed-holding-A "2" KILL "-" 3 60 4 &
wait; echo "logs in $T"
