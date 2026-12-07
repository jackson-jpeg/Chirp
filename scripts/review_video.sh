#!/bin/bash
# The App Review screen recording, from the VPS (the studio's App Review rule, part 2): XCUITest plays
# the installed TestFlight build on Jackson's plugged-in iPhone while PhoneRec records its screen on the
# Mac. Ported from Crease Cracker's scripts/review_video.sh (2026-12-07); docs/review-recording.md.
#
#   scripts/review_video.sh check                the phone: connected, unlocked, iOS >= 26.0, Developer
#                                                Mode; and whether chirpchirps.com/review/ is live
#   scripts/review_video.sh prepare              copy review-recorder/ to the Mac, build PhoneRec.app and
#                                                the UI test runner for the phone (no app is launched)
#   scripts/review_video.sh record "2.0.0 (12)"  install that build from TestFlight, record the flow, trim,
#                                                host it on chirpchirps.com/review/, print the URL
#   scripts/review_video.sh rehearse             the same flow on "Shared iPhone Pro Max A" (app built from
#                                                /root/Chirp after san sync), recorded and trimmed; video
#                                                kept in build/review-rehearsal/
#   scripts/review_video.sh clean                delete this tool's Mac folder (~/chirp-review), after the
#                                                sitting
#   scripts/review_video.sh room | verify <file> | selftest
#
# Every Mac step is one tool per ssh call (house rule). The phone and the Mac's capture are taken under
# the mac-sim lock (hub-lock), so no Simulator job runs beside it. Nothing here buys or submits anything.
set -euo pipefail
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"   # hub-lock runs this again from the repo root
cd "$(dirname "$0")/.."

PHONE_NAME="Jackson’s Sacre Bleu"
MIN_IOS=26.0                               # v2/project.yml deploymentTarget
APP_ID=com.jacksonmsanger.chirpchirp
REC_ID=com.jacksonmsanger.chirpchirp.reviewrecorder
MAC_HOME=/Users/jackson
MAC_DIR=chirp-review                       # in the Mac home; this tool's own folder (all Mac scratch)
MAC_ABS=$MAC_HOME/$MAC_DIR
MAC_APP=Chirp/v2                           # the synced repo's XcodeGen project, in the Mac home
# Files outside the site tree, so deploy.sh's rsync --delete of /root/chirpchirps-site never touches
# them; site-deploy/nginx.conf serves them with `location ^~ /review/` (as Crease Cracker does).
REVIEW_DIR=${REVIEW_DIR:-/srv/chirpchirps/review}
SITE=https://chirpchirps.com/review
NGINX_LIVE=${NGINX_LIVE:-/etc/nginx/sites-available/chirpchirps}
TEAM=2MU4PC84GZ
# Device signing, kept from Crease Cracker (2026-11-19): Xcode's automatic signing picks the login
# keychain's Apple Development identity, which codesign cannot use over ssh (errSecInternalComponent).
# So the recorder is built unsigned and signed here, inside out, with the sanger-ci keychain's identity
# and the team's wildcard development profile (it covers $REC_ID too: same team).
SIGN_ID=${REVIEW_SIGN_ID:-007D4824D01D061C40FC3AB2A6ADD78AA12D6E94}
SIGN_PROFILE=${REVIEW_SIGN_PROFILE:-4d7aa951-836a-4830-b2f6-e2d7f62c89c4}
SIGN_KC=$MAC_HOME/Library/Keychains/sanger-ci.keychain-db
MAC=macbook-tunnel                         # keychain, signing, devices, GUI: the tunnel

# VPS scratch (house rule: /root/scratch/<session>/): deleted when the run succeeds, kept and named on a
# failure so its logs can be read.
SCRATCH=${SCRATCH:-/root/scratch/chirp-review/$(date -u +%Y%m%d-%H%M%S)-$$}
mkdir -p "$SCRATCH"
EXTRA_CLEANUP=""
on_exit() {
  local rc=$?
  [ -z "$EXTRA_CLEANUP" ] || $EXTRA_CLEANUP || true
  if [ $rc -eq 0 ] || rmdir "$SCRATCH" 2>/dev/null; then rm -rf "$SCRATCH"
  else echo "logs kept in $SCRATCH (delete it once read)" >&2; fi
  rmdir "$(dirname "$SCRATCH")" 2>/dev/null || true   # the parent, when no other run's logs are in it
}
trap on_exit EXIT

# ssh that retries only when the connection itself fails (exit 255), up to 4 tries 3 s apart (Crease
# Cracker 2026-11-19: the tunnel's sshd closed every other new connection under load). Only for
# idempotent calls (codesign --force, reads).
ssh_retry() {
  local i rc=255
  for i in 1 2 3 4; do
    ssh "$@" && return 0
    rc=$?; [ $rc -eq 255 ] || return $rc
    echo "ssh: connection dropped, try $i of 4" >&2; sleep 3
  done
  return $rc
}

scp_retry() {   # the same for scp (exit 1 on a dropped connection, so it retries any failure: reads only)
  local i
  for i in 1 2 3 4; do
    scp "$@" && return 0
    echo "scp: failed, try $i of 4" >&2; sleep 3
  done
  return 1
}

phone_id() {
  ssh_retry macbook "mkdir -p $MAC_DIR" >/dev/null
  ssh_retry $MAC "xcrun devicectl list devices --json-output $MAC_ABS/devices.json --quiet" >/dev/null
  scp_retry -q "macbook:$MAC_DIR/devices.json" "$SCRATCH/devices.json"
  ssh_retry macbook "rm -f $MAC_DIR/devices.json"
  python3 - "$SCRATCH/devices.json" "$PHONE_NAME" "$MIN_IOS" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))['result']['devices']
want, minv = sys.argv[2], tuple(int(x) for x in sys.argv[3].split('.'))
for x in d:
    p = x.get('deviceProperties', {}); h = x.get('hardwareProperties', {}); c = x.get('connectionProperties', {})
    if p.get('name') != want: continue
    ver = p.get('osVersionNumber', '0')
    ok_ver = tuple(int(v) for v in ver.split('.')[:2]) >= minv
    print(f"phone: {want} {h.get('marketingName')} iOS {ver} transport={c.get('transportType')} "
          f"tunnel={c.get('tunnelState')} pairing={c.get('pairingState')} developerMode={p.get('developerModeStatus')}",
          file=sys.stderr)
    if not ok_ver:
        print(f"FAIL: iOS {ver} is below the app's minimum {sys.argv[3]}. On the iPhone: Settings > General > Software Update.", file=sys.stderr); sys.exit(2)
    if p.get('developerModeStatus') != 'enabled':
        print("FAIL: Developer Mode is off. On the iPhone: Settings > Privacy & Security > Developer Mode, then restart.", file=sys.stderr); sys.exit(2)
    if c.get('transportType') != 'wired' or c.get('tunnelState') != 'connected':
        print("FAIL: plug the iPhone into the Mac with the cable and unlock it.", file=sys.stderr); sys.exit(2)
    print(x['hardwareProperties']['udid']); sys.exit(0)
print(f"FAIL: {want} is not listed by devicectl", file=sys.stderr); sys.exit(2)
PY
}

# chirpchirps.com serves $REVIEW_DIR only once site-deploy/nginx.conf (with its /review/ location) has
# been installed by site-deploy/deploy.sh. Until then a video is made and kept, not hosted.
review_location_live() {   # $1 the nginx config to read (default: the live one)
  grep -qE "^[[:space:]]*alias[[:space:]]+$REVIEW_DIR/;" "${1:-$NGINX_LIVE}" 2>/dev/null
}

sign_for_device() {   # signs the unsigned device build in ~/$MAC_DIR/build, inside out (see SIGN_ID above)
  local P=$MAC_DIR/build/Build/Products/Debug-iphoneos
  local prof="Library/Developer/Xcode/UserData/Provisioning Profiles/$SIGN_PROFILE.mobileprovision"
  # The keychain password is read on the Mac from its own env file; it never crosses to the VPS.
  local unlock=". ~/.sanger-build/secrets.env && security unlock-keychain -p \"\$SANGER_CI_KEYCHAIN_PASSWORD\" $SIGN_KC"
  local app bid item
  for app in RecorderHost.app ReviewFlowUITests-Runner.app; do
    bid=$(ssh_retry $MAC "/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' $P/$app/Info.plist")
    [ -n "$bid" ] || { echo "FAIL: no bundle id in $app"; exit 1; }
    cat > "$SCRATCH/ent.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>$TEAM.$bid</string>
<key>com.apple.developer.team-identifier</key><string>$TEAM</string>
<key>get-task-allow</key><true/>
<key>keychain-access-groups</key><array><string>$TEAM.$bid</string></array>
</dict></plist>
EOF
    scp -q "$SCRATCH/ent.plist" "macbook:$MAC_DIR/ent-$app.plist"
    ssh_retry $MAC "cp '$prof' $P/$app/embedded.mobileprovision"
    # -depth lists the innermost bundles first, the order codesign needs.
    ssh_retry $MAC "cd $P/$app && find . -depth -name '*.framework' -o -depth -name '*.dylib' -o -depth -name '*.xctest' -o -depth -name '*.appex'" > "$SCRATCH/nested.txt"
    while IFS= read -r item; do
      [ -n "$item" ] || continue
      ssh_retry -n $MAC "$unlock && codesign --force --sign $SIGN_ID --keychain $SIGN_KC --timestamp=none $P/$app/$item" \
        || { echo "FAIL: signing $app/$item"; exit 1; }
    done < "$SCRATCH/nested.txt"
    ssh_retry $MAC "$unlock && codesign --force --sign $SIGN_ID --keychain $SIGN_KC --timestamp=none --entitlements $MAC_DIR/ent-$app.plist $P/$app" \
      || { echo "FAIL: signing $app"; exit 1; }
    ssh_retry $MAC "codesign --verify --deep --strict $P/$app" || { echo "FAIL: $app does not verify"; exit 1; }
    echo "signed: $app ($bid, $(grep -c . "$SCRATCH/nested.txt") nested)"
  done
}

prepare() {
  ssh macbook "mkdir -p $MAC_DIR"
  scp -q -r review-recorder/project.yml review-recorder/Host review-recorder/UITests review-recorder/phonerec "macbook:$MAC_DIR/"
  # PhoneRec.app: a bundle, so macOS asks once for the camera (a bare binary run over ssh cannot ask).
  ssh $MAC "cd $MAC_DIR && swiftc -O -o phonerec/phonerec phonerec/main.swift"
  ssh macbook "rm -rf $MAC_DIR/PhoneRec.app"
  ssh macbook "mkdir -p $MAC_DIR/PhoneRec.app/Contents/MacOS"
  ssh macbook "cp $MAC_DIR/phonerec/Info.plist $MAC_DIR/PhoneRec.app/Contents/Info.plist"
  ssh macbook "cp $MAC_DIR/phonerec/phonerec $MAC_DIR/PhoneRec.app/Contents/MacOS/phonerec"
  ssh $MAC "codesign --force --sign - $MAC_DIR/PhoneRec.app"
  ssh $MAC "cd $MAC_DIR && /opt/homebrew/bin/xcodegen generate --quiet"
  ssh macbook "rm -rf $MAC_DIR/build"
  ssh $MAC "cd $MAC_DIR && xcodebuild build-for-testing -project ReviewRecorder.xcodeproj -scheme ReviewRecorder -destination generic/platform=iOS -derivedDataPath build DEVELOPMENT_TEAM=$TEAM CODE_SIGNING_ALLOWED=NO -quiet" > "$SCRATCH/prepare-build.log" 2>&1 \
    || { tail -40 "$SCRATCH/prepare-build.log"; echo "FAIL: recorder build"; exit 1; }
  sign_for_device
  runner_digest | ssh macbook "cat > $MAC_DIR/prepared.digest"
  echo "prepared: PhoneRec.app and the UI test runner are built on the Mac in ~/$MAC_DIR (digest $(runner_digest))"
}

# The recorder's sources as one digest. `prepare` leaves it on the Mac beside the runner it built; `record`
# compares, so a take never runs a runner older than the repo (Crease Cracker, 2026-11-19).
runner_digest() {
  find review-recorder/project.yml review-recorder/Host review-recorder/UITests -type f ! -name '.*' -print0 \
    | LC_ALL=C sort -z | xargs -0 cat | sha256sum | cut -c1-16
}

runner_fresh() {   # $1 the repo's digest, $2 the Mac's; 0 when the runner was built from these sources
  [ -n "$1" ] && [ "$1" = "$2" ]
}

run_test() {   # $1 phone udid, $2 test name, $3 build label; output to $SCRATCH/<name>.log
  local udid=$1 name=$2 build=$3
  ssh $MAC ". ~/.sanger-build/secrets.env && { [ ! -f $SIGN_KC ] || security unlock-keychain -p \"\$SANGER_CI_KEYCHAIN_PASSWORD\" $SIGN_KC; } && cd $MAC_DIR && TEST_RUNNER_CHIRP_BUILD='$build' xcodebuild test-without-building -project ReviewRecorder.xcodeproj -scheme ReviewRecorder -destination id=$udid -derivedDataPath build -only-testing:ReviewFlowUITests/ReviewFlowTests/$name" > "$SCRATCH/$name.log" 2>&1
}

# The hosted video as App Review's browser gets it: 200 as video/mp4, a byte range answered 206 (Safari
# asks for ranges before it plays), the moov atom at the front (faststart), and over 60 s long (the
# flow is about two and a half minutes; a cut-short trim fails here, not in review).
MIN_SECONDS=60
verify_hosted() {   # $1 public URL, $2 the local file
  local url=$1 file=$2 head range dur
  head=$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "$url")
  range=$(curl -s -o /dev/null -r 0-1023 -w '%{http_code} %{size_download}' "$url")
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$file")
  echo "hosted: $head; range: $range; duration: ${dur} s"
  [ "$head" = "200 video/mp4" ] || { echo "FAIL: $url answers '$head', not '200 video/mp4'"; return 1; }
  [ "$range" = "206 1024" ] || { echo "FAIL: $url answers a byte range with '$range', not '206 1024'"; return 1; }
  LC_ALL=C grep -aq moov < <(head -c 65536 "$file") || { echo "FAIL: $file has no moov atom in its first 64 KB (not faststart)"; return 1; }
  awk -v d="$dur" -v m="$MIN_SECONDS" 'BEGIN{exit !(d + 0 > m)}' || { echo "FAIL: $file is ${dur} s long; the flow takes over $MIN_SECONDS s"; return 1; }
  echo "hosted ok: $url"
}

# The build on the phone must be the one named ("2.0.0 (12)" = version 2.0.0, bundle version 12): a
# higher-numbered older build can sit in TestFlight as "newest" (Crease Cracker, 2026-11-19 15:15 UTC).
build_matches() {   # build_matches "2.0.0 (12)" "2.0.0" "12"
  [ "$1" = "$2 ($3)" ]
}
installed_version() {   # stdin: `devicectl device info apps` output; prints "<version> <bundle version>"
  awk -v id="$APP_ID" '{for (i = 1; i <= NF; i++) if ($i == id) {print $(i + 1), $(i + 2); exit}}'
}
installed_is() {
  local udid=$1 want=$2 line
  line=$(ssh_retry $MAC "xcrun devicectl device info apps --device $udid --bundle-id $APP_ID" | installed_version)
  set -- $line
  if ! build_matches "$want" "${1:-}" "${2:-}"; then
    echo "FAIL: the phone has ChirpChirps ${1:-none} (${2:-none}), not $want. In TestFlight: ChirpChirps, Previous Builds, pick it, Install."
    exit 1
  fi
  echo "installed: $want"
}

# The trim window from the test's MARK lines: 1 s before "launch" to 1 s after "end". t0 is when the
# recording started (VPS clock); MARK times are the phone's clock (close enough with the 1 s margin).
trim_window() {   # $1 test log, $2 t0; prints "<start> <end>" or nothing
  awk -v t0="$2" '
    /^MARK launch /{s = $3 - t0 - 1; if (s < 0) s = 0; have_s = 1}
    /^MARK end /{e = $3 - t0 + 1; have_e = 1}
    END{if (have_s && have_e && e > s) printf "%.2f %.2f\n", s, e}' "$1"
}

record() {
  local build=${1:?usage: record \"2.0.0 (12)\"}
  local version=${build%% *}
  mac_room
  if review_location_live; then
    echo "hosting: chirpchirps.com/review/ is live ($REVIEW_DIR)"
  else
    echo "hosting: chirpchirps.com/review/ is NOT live yet (site-deploy/nginx.conf not deployed); the video will be kept in $REVIEW_DIR, not checked online"
  fi
  local want have
  want=$(runner_digest); have=$(ssh macbook "cat $MAC_DIR/prepared.digest 2>/dev/null" || true)
  if ! runner_fresh "$want" "$have"; then
    echo "the runner on the Mac (${have:-none}) is not built from these sources ($want): preparing again"
    prepare
    have=$(ssh macbook "cat $MAC_DIR/prepared.digest 2>/dev/null" || true)
    runner_fresh "$want" "$have" || { echo "FAIL: the runner is still not built from these sources after prepare"; exit 1; }
  fi
  echo "runner: built from these sources ($want)"
  local udid; udid=$(phone_id)
  # REVIEW_SKIP_TESTFLIGHT=1: the build is already installed on the phone.
  if [ "${REVIEW_SKIP_TESTFLIGHT:-}" != 1 ]; then
    echo "installing $build from TestFlight"
    run_test "$udid" test1InstallFromTestFlight "$build" || { tail -40 "$SCRATCH/test1InstallFromTestFlight.log"; exit 1; }
  fi
  installed_is "$udid" "$build"
  local stamp; stamp=$(date -u +%Y%m%d-%H%M%S)
  local mov="$MAC_DIR/review-$stamp.mov"
  ssh macbook "rm -f $MAC_DIR/phonerec-stop $MAC_DIR/phonerec.log"
  ssh $MAC "open -a $MAC_ABS/PhoneRec.app --stdout $MAC_ABS/phonerec.log --stderr $MAC_ABS/phonerec.log --args $MAC_HOME/$mov --stop-file $MAC_ABS/phonerec-stop --seconds 900"
  local i
  for i in $(seq 1 60); do
    ssh macbook "grep -q '^recording:' $MAC_DIR/phonerec.log 2>/dev/null" && break
    ssh macbook "grep -q 'phonerec:' $MAC_DIR/phonerec.log 2>/dev/null" && { ssh macbook "cat $MAC_DIR/phonerec.log"; exit 1; }
    sleep 1
  done
  ssh macbook "cat $MAC_DIR/phonerec.log"
  # No "recording:" line means PhoneRec has no camera access (macOS asks once, on the Mac's screen): stop
  # before the flow, so the phone is not played for an empty file.
  ssh macbook "grep -q '^recording:' $MAC_DIR/phonerec.log" || {
    ssh macbook "touch $MAC_DIR/phonerec-stop"
    echo "FAIL: PhoneRec is not recording. On the Mac: System Settings > Privacy & Security > Camera, turn on PhoneRec."; exit 1; }
  local t0; t0=$(date +%s.%N)
  echo "recording; playing the flow"
  local st=0
  run_test "$udid" test2ReviewFlow "$build" || st=$?
  ssh macbook "touch $MAC_DIR/phonerec-stop"
  for i in $(seq 1 40); do ssh macbook "grep -q '^saved:' $MAC_DIR/phonerec.log" && break; sleep 1; done
  ssh macbook "cat $MAC_DIR/phonerec.log"
  grep -E '^MARK|check-in:|big-birdhouse:' "$SCRATCH/test2ReviewFlow.log" || true
  if [ $st -ne 0 ]; then
    tail -60 "$SCRATCH/test2ReviewFlow.log"
    echo "--- what XCTest said:"; test_failures "$SCRATCH/test2ReviewFlow.log"
    echo "FAIL: the flow did not finish; the raw recording is ~/$mov on the Mac (delete it with: scripts/review_video.sh clean)"; exit 1; fi
  local win start end
  win=$(trim_window "$SCRATCH/test2ReviewFlow.log" "$t0")
  [ -n "$win" ] || { echo "FAIL: no MARK launch/end lines to trim by; the raw recording is ~/$mov on the Mac"; exit 1; }
  read -r start end <<<"$win"
  local name; name="chirpchirps-$version-$(openssl rand -hex 6).mp4"
  ssh $MAC "/opt/homebrew/bin/ffmpeg -v error -y -ss $start -to $end -i $MAC_HOME/$mov -c:v libx264 -preset slow -crf 22 -pix_fmt yuv420p -vf 'scale=min(1080\,iw):-2' -c:a aac -movflags +faststart $MAC_ABS/$name"
  scp_retry -q "macbook:$MAC_DIR/$name" "$SCRATCH/$name"
  install -d -m 755 "$REVIEW_DIR"
  install -m 644 "$SCRATCH/$name" "$REVIEW_DIR/$name"
  ssh macbook "rm -f $MAC_HOME/$mov $MAC_ABS/$name"
  echo "trim: $start s to $end s; duration $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$REVIEW_DIR/$name") s"
  if ! review_location_live; then
    echo "NOT HOSTED YET: the video is $REVIEW_DIR/$name on the VPS. chirpchirps.com does not serve /review/"
    echo "until site-deploy/nginx.conf is deployed (bash site-deploy/deploy.sh). Then check it with:"
    echo "  bash scripts/review_video.sh verify $name"
    echo "and its link will be $SITE/$name"
    exit 0
  fi
  verify_hosted "$SITE/$name" "$REVIEW_DIR/$name" || exit 1
  echo "VIDEO $SITE/$name"
}

# The take, rehearsed on a Shared simulator: the app built from the synced /root/Chirp tree, the same
# test2ReviewFlow (CHIRP_REHEARSAL=1), recorded with simctl and trimmed exactly as record() trims. The
# video stays on the VPS (build/review-rehearsal/), never hosted. After it: both apps uninstalled (that
# erases the app's data), the simulator shut down, this job's build folders and the raw video deleted.
REHEARSE_SIM=${REHEARSE_SIM:-Shared iPhone Pro Max A}
REHEARSE_UDID=""
rehearse_cleanup() {
  [ -n "$REHEARSE_UDID" ] || return 0
  local udid=$REHEARSE_UDID b
  ssh $MAC "kill -INT \$(cat $MAC_ABS/simrec.pid 2>/dev/null) 2>/dev/null; rm -f $MAC_ABS/simrec.pid" || true
  for b in $APP_ID $REC_ID $REC_ID.uitests.xctrunner; do
    ssh $MAC "xcrun simctl uninstall $udid $b" || true
  done
  ssh $MAC "xcrun simctl shutdown $udid" || true
  ssh macbook "rm -rf $MAC_DIR/appbuild $MAC_DIR/simbuild $MAC_DIR/rehearsal.mov $MAC_DIR/rehearsal.mp4 $MAC_DIR/simrec.log" || true
  echo "rehearse: cleaned up (apps uninstalled, $REHEARSE_SIM shut down, build folders and raw video deleted)"
}

# Room on the Mac before a recording. The disk floor is the Mac disk policy's hard 5 GB. The swap ceiling
# is the lead's order of 2026-11-19: recordings failed above 6 GB of swap used, so over it nothing records
# unless REVIEW_SWAP_OK=1 (said in the output, and in the handoff by whoever set it).
DISK_FLOOR_KB=$((5 * 1048576))
SWAP_CEILING_MB=6144
room_verdict() {   # $1 a df -k data line, $2 sysctl vm.swapusage; prints the reading, returns 1 if no room
  local free_kb used_mb
  free_kb=$(awk '{print $4}' <<<"$1")
  used_mb=$(sed -n 's/.*used = \([0-9.]*\)M.*/\1/p' <<<"$2")
  [[ "$free_kb" =~ ^[0-9]+$ ]] || { echo "FAIL: cannot read the Mac's free disk from: $1"; return 1; }
  [[ "$used_mb" =~ ^[0-9.]+$ ]] || { echo "FAIL: cannot read the Mac's swap from: $2"; return 1; }
  echo "swap used: ${used_mb%.*} MB (ceiling $SWAP_CEILING_MB)"
  [ "$free_kb" -ge "$DISK_FLOOR_KB" ] || { echo "FAIL: the Mac is under the 5 GB hard floor; no Mac job starts"; return 1; }
  if [ "${used_mb%.*}" -gt "$SWAP_CEILING_MB" ]; then
    if [ "${REVIEW_SWAP_OK:-}" = 1 ]; then
      echo "WARN: swap is over the ceiling; going on because REVIEW_SWAP_OK=1"
    else
      echo "FAIL: the Mac's swap is over 6 GB, where recordings fail. Restart the Mac first, or set REVIEW_SWAP_OK=1 to go on anyway"
      return 1
    fi
  fi
}
mac_room() {
  local df_line swap_line
  df_line=$(ssh macbook "df -k ~" | awk 'NR==2')
  swap_line=$(ssh macbook "sysctl -n vm.swapusage")
  room_verdict "$df_line" "$swap_line" || exit 1
}

# A simulator boot that ends "Data Migration Failed" still exits 0, then the test runner never connects
# and is killed after about 10 minutes (Crease Cracker NEXT 170).
boot_ok() {   # $1 a `simctl bootstatus -b` log; 1 on a bad boot
  ! grep -q 'Data Migration Failed' "$1"
}

# What XCTest says went wrong.
test_failures() {   # $1 an xcodebuild test log; prints the failure lines, at most 20
  grep -E 'error: |XCTAssert|Test crashed|encountered an error|failed \(|Failing tests:|^\s+ReviewFlowTests' "$1" | head -20 || true
}

rehearse() {
  mac_room
  san sync chirp
  ssh macbook "mkdir -p $MAC_DIR"
  scp -q -r review-recorder/project.yml review-recorder/Host review-recorder/UITests "macbook:$MAC_DIR/"
  ssh $MAC "xcrun simctl list devices available --json" > "$SCRATCH/sims.json"
  local udid
  udid=$(python3 - "$SCRATCH/sims.json" "$REHEARSE_SIM" <<'PY'
import json, sys
for rt, devs in json.load(open(sys.argv[1]))['devices'].items():
    for d in devs:
        if d['name'] == sys.argv[2]: print(d['udid']); sys.exit(0)
sys.exit(f"FAIL: no simulator named {sys.argv[2]} (never create one: the four shared ones only)")
PY
)
  echo "simulator: $REHEARSE_SIM $udid"
  REHEARSE_UDID=$udid
  EXTRA_CLEANUP=rehearse_cleanup
  ssh $MAC "cd $MAC_APP && /opt/homebrew/bin/xcodegen generate --quiet"
  echo "building the app for the simulator"
  ssh $MAC "cd $MAC_APP && xcodebuild build -project ChirpChirps.xcodeproj -scheme Chirp -configuration Debug -destination id=$udid -derivedDataPath $MAC_ABS/appbuild -quiet" > "$SCRATCH/appbuild.log" 2>&1 \
    || { tail -40 "$SCRATCH/appbuild.log"; echo "FAIL: app build"; exit 1; }
  ssh $MAC "cd $MAC_DIR && /opt/homebrew/bin/xcodegen generate --quiet"
  echo "building the recorder for the simulator"
  ssh $MAC "cd $MAC_DIR && xcodebuild build-for-testing -project ReviewRecorder.xcodeproj -scheme ReviewRecorder -destination id=$udid -derivedDataPath simbuild CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual -quiet" > "$SCRATCH/recbuild.log" 2>&1 \
    || { tail -40 "$SCRATCH/recbuild.log"; echo "FAIL: recorder build"; exit 1; }
  ssh $MAC "xcrun simctl boot $udid" || true
  ssh $MAC "xcrun simctl bootstatus $udid -b" > "$SCRATCH/bootstatus.log" 2>&1 || { tail -20 "$SCRATCH/bootstatus.log"; echo "FAIL: boot"; exit 1; }
  if ! boot_ok "$SCRATCH/bootstatus.log"; then
    echo "boot: 'Data Migration Failed'; shutting down and booting once more"
    ssh $MAC "xcrun simctl shutdown $udid" || true
    ssh $MAC "xcrun simctl boot $udid" || true
    ssh $MAC "xcrun simctl bootstatus $udid -b" > "$SCRATCH/bootstatus.log" 2>&1 || true
    boot_ok "$SCRATCH/bootstatus.log" || { tail -5 "$SCRATCH/bootstatus.log"; echo "FAIL: $REHEARSE_SIM boots with 'Data Migration Failed' twice: a simulator fault, not the flow. Nothing was played"; exit 1; }
  fi
  # A fresh install, so the run shows iOS's location prompt as a fresh TestFlight install would.
  ssh $MAC "xcrun simctl uninstall $udid $APP_ID" || true
  ssh $MAC "xcrun simctl install $udid $MAC_ABS/appbuild/Build/Products/Debug-iphonesimulator/Chirp.app"
  ssh $MAC "nohup xcrun simctl io $udid recordVideo --codec h264 --force $MAC_ABS/rehearsal.mov < /dev/null > $MAC_ABS/simrec.log 2>&1 & echo \$! > $MAC_ABS/simrec.pid"
  local t0; t0=$(date +%s.%N)   # the recording's zero, as near as the VPS can see it (1 s trim margin)
  sleep 3
  echo "recording; playing the flow (rehearsal)"
  local st=0
  ssh $MAC "cd $MAC_DIR && TEST_RUNNER_CHIRP_REHEARSAL=1 xcodebuild test-without-building -project ReviewRecorder.xcodeproj -scheme ReviewRecorder -destination id=$udid -derivedDataPath simbuild -only-testing:ReviewFlowUITests/ReviewFlowTests/test2ReviewFlow" > "$SCRATCH/test2ReviewFlow.log" 2>&1 || st=$?
  ssh $MAC "kill -INT \$(cat $MAC_ABS/simrec.pid) && rm -f $MAC_ABS/simrec.pid" || true
  sleep 4
  grep -E '^MARK|REHEARSAL|check-in:|big-birdhouse:' "$SCRATCH/test2ReviewFlow.log" || true
  if [ $st -ne 0 ]; then
    tail -60 "$SCRATCH/test2ReviewFlow.log"
    echo "--- what XCTest said:"; test_failures "$SCRATCH/test2ReviewFlow.log"
    echo "FAIL: the flow did not finish on the simulator"; exit 1; fi
  local win start end
  win=$(trim_window "$SCRATCH/test2ReviewFlow.log" "$t0")
  [ -n "$win" ] || { echo "FAIL: no MARK launch/end lines to trim by"; exit 1; }
  read -r start end <<<"$win"
  ssh $MAC "/opt/homebrew/bin/ffmpeg -v error -y -ss $start -to $end -i $MAC_ABS/rehearsal.mov -c:v libx264 -preset fast -crf 26 -pix_fmt yuv420p -vf 'scale=min(1080\,iw):-2' -movflags +faststart $MAC_ABS/rehearsal.mp4"
  mkdir -p build/review-rehearsal
  local out; out="build/review-rehearsal/rehearsal-$(date -u +%Y%m%d-%H%M%S).mp4"
  scp -q "macbook:$MAC_DIR/rehearsal.mp4" "$out"
  cp "$SCRATCH/test2ReviewFlow.log" "${out%.mp4}.log"
  echo "trim: $start s to $end s; duration $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out") s"
  echo "REHEARSED $out"
}

clean() {   # the tool's own Mac folder only: runner, PhoneRec.app, any raw recording left by a failed take
  ssh macbook "rm -rf $MAC_DIR"
  echo "clean: deleted ~/$MAC_DIR on the Mac"
}

selftest() {   # offline: the guards' verdicts on fixed readings (no Mac, no network)
  local ok=0 bad=0 df_ok df_low sw_lo sw_hi
  pass() { ok=$((ok + 1)); }
  fail() { bad=$((bad + 1)); echo "selftest FAIL: $1"; }
  df_ok='/dev/disk3s5 239362496 200000000 11534336 95% 1 0 100% /System/Volumes/Data'
  df_low='/dev/disk3s5 239362496 230000000 4194304 99% 1 0 100% /System/Volumes/Data'
  sw_lo='total = 9216.00M  used = 2048.25M  free = 7167.75M  (encrypted)'
  sw_hi='total = 9216.00M  used = 7653.50M  free = 1562.50M  (encrypted)'
  t() {   # $1 want (0 room, 1 none), $2 name, rest: env and readings
    local want=$1 name=$2 got=0; shift 2
    (REVIEW_SWAP_OK=$1; room_verdict "$2" "$3") >/dev/null || got=1
    if [ "$got" = "$want" ]; then pass; else fail "$name (got $got, want $want)"; fi
  }
  t 0 'room'                 ''  "$df_ok"  "$sw_lo"
  t 1 'low disk'             ''  "$df_low" "$sw_lo"
  t 1 'high swap'            ''  "$df_ok"  "$sw_hi"
  t 0 'high swap, override'  1   "$df_ok"  "$sw_hi"
  t 1 'low disk, override'   1   "$df_low" "$sw_hi"
  t 1 'unreadable swap'      ''  "$df_ok"  'garbage'
  t 1 'unreadable disk'      ''  ''        "$sw_lo"
  t 1 'swap exactly over'    ''  "$df_ok"  'total = 9216.00M  used = 6145.00M  free = 3071.00M  (encrypted)'
  t 0 'swap at the ceiling'  ''  "$df_ok"  'total = 9216.00M  used = 6144.90M  free = 3071.10M  (encrypted)'
  local d; d=$(mktemp -d -p "$SCRATCH")
  printf 'Waiting on BackBoard\nStatus=3, isTerminal=YES, Elapsed=00:07.\n\tData Migration Failed\n' > "$d/bad"
  printf 'Waiting on BackBoard\nStatus=4, isTerminal=YES, Elapsed=00:09.\n' > "$d/good"
  if ! boot_ok "$d/bad"; then pass; else fail 'bad boot passed'; fi
  if boot_ok "$d/good"; then pass; else fail 'good boot failed'; fi
  printf 'noise\n/x/ReviewFlowTests.swift:148: error: -[ReviewFlowTests test2ReviewFlow] : XCTAssertTrue failed - No Big Birdhouse sheet\nmore noise\n' > "$d/fail.log"
  if test_failures "$d/fail.log" | grep -q 'No Big Birdhouse sheet'; then pass; else fail 'assertion line not printed'; fi
  printf 'ReviewFlowUITests-Runner (15095) encountered an error (Test crashed with signal kill before establishing connection.)\n' > "$d/crash.log"
  if [ -n "$(test_failures "$d/crash.log")" ]; then pass; else fail 'runner crash not printed'; fi
  m() {   # $1 want, $2 name, rest: build_matches arguments
    local want=$1 name=$2 got=0; shift 2
    build_matches "$@" || got=1
    if [ "$got" = "$want" ]; then pass; else fail "$name (got $got, want $want)"; fi
  }
  m 0 'build 12 installed'       '2.0.0 (12)' 2.0.0 12
  m 1 'old Mac build installed'  '2.0.0 (12)' 2.0.0 202611172244
  m 1 'build 120 is not 12'      '2.0.0 (12)' 2.0.0 120
  m 1 '1.0 still installed'      '2.0.0 (12)' 1.0 12
  m 1 'nothing installed'        '2.0.0 (12)' '' ''
  # devicectl's app table: the name may be one word or more; the version follows the bundle id.
  local apps='Name          Bundle Identifier                 Version   Bundle Version
----------    ------------------------------    -------   --------------
ChirpChirps   com.jacksonmsanger.chirpchirp     2.0.0     12'
  if [ "$(installed_version <<<"$apps")" = "2.0.0 12" ]; then pass; else fail "installed_version read '$(installed_version <<<"$apps")'"; fi
  local other='Name    Bundle Identifier                         Version   Bundle Version
Live    com.jacksonmsanger.chirpchirp.live-activity  2.0.0     12'
  if [ -z "$(installed_version <<<"$other")" ]; then pass; else fail 'installed_version matched another bundle id'; fi
  f() {   # $1 want, $2 name, $3 repo digest, $4 Mac digest
    local got=0; runner_fresh "$3" "$4" || got=1
    if [ "$got" = "$1" ]; then pass; else fail "$2 (got $got, want $1)"; fi
  }
  f 0 'runner fresh'           abc123 abc123
  f 1 'runner stale'           abc123 def456
  f 1 'runner never prepared'  abc123 ''
  f 1 'no repo digest'         ''     ''
  if [ -n "$(runner_digest)" ]; then pass; else fail 'runner_digest empty'; fi
  # Trim window: 1 s before launch, 1 s after end, never below 0; nothing without both marks.
  printf 'x\nMARK launch 1000.50\nMARK talk 1010.00\nMARK end 1150.25\n' > "$d/marks.log"
  if [ "$(trim_window "$d/marks.log" 995.00)" = "4.50 156.25" ]; then pass; else fail "trim window '$(trim_window "$d/marks.log" 995.00)'"; fi
  if [ "$(trim_window "$d/marks.log" 1000.00)" = "0.00 151.25" ]; then pass; else fail "trim window clamp '$(trim_window "$d/marks.log" 1000.00)'"; fi
  printf 'MARK launch 1000.50\n' > "$d/nomark.log"
  if [ -z "$(trim_window "$d/nomark.log" 995.00)" ]; then pass; else fail 'trim window without an end mark'; fi
  # Hosting: the repo's nginx.conf serves $REVIEW_DIR; a config without the location does not.
  if review_location_live site-deploy/nginx.conf; then pass; else fail "site-deploy/nginx.conf has no 'alias $REVIEW_DIR/;'"; fi
  printf 'server {\n    root /root/chirpchirps-site;\n}\n' > "$d/nginx-old.conf"
  if ! review_location_live "$d/nginx-old.conf"; then pass; else fail 'a config without /review/ counted as live'; fi
  # The recorder's bundle ids and the flow's selectors are the ones this script and the app use.
  if grep -q "PRODUCT_BUNDLE_IDENTIFIER: $REC_ID$" review-recorder/project.yml \
     && grep -q "PRODUCT_BUNDLE_IDENTIFIER: $REC_ID.uitests$" review-recorder/project.yml; then pass; else fail 'recorder bundle ids'; fi
  if grep -q "\"$APP_ID\"" review-recorder/UITests/ReviewFlowTests.swift; then pass; else fail 'the flow does not drive $APP_ID'; fi
  local id
  for id in welcome.demo talk.leaveDemo chat.send talk.birdhouseMenu rollCall.primary welcome.start birdhouse.name birdhouse.next bigBirdhouse.notNow bigBirdhouse.restore bigBirdhouse.buy; do
    if grep -rqF "\"$id\"" v2/App/Sources && grep -qF "\"$id\"" review-recorder/UITests/ReviewFlowTests.swift; then pass; else fail "selector $id not in both the app and the flow"; fi
  done
  if grep -qF 'comes with Big Birdhouse' v2/App/Sources/Screens/MakeBirdView.swift; then pass; else fail "MakeBirdView's locked color label changed"; fi
  # No em dash in what this script prints (comments aside).
  if ! grep -v '^\s*#' "$SELF" | grep -q $'\xe2\x80\x94'; then pass; else fail 'em dash in printed text'; fi
  echo "review_video selftest: $ok of $((ok + bad)) ok"
  [ "$bad" = 0 ]
}

case "${1:-}" in
  check) phone_id
         if review_location_live; then echo "hosting: chirpchirps.com/review/ is live" >&2
         else echo "hosting: chirpchirps.com/review/ is not live yet (deploy site-deploy/nginx.conf first)" >&2; fi ;;
  room) mac_room ;;
  verify) verify_hosted "$SITE/${2:?usage: verify <file name in $REVIEW_DIR>}" "$REVIEW_DIR/$2" ;;
  selftest|_selftest) selftest ;;
  rehearse) hub-lock mac-sim --label chirp-review-rehearse -- "$SELF" _rehearse ;;
  _rehearse) rehearse ;;
  prepare) hub-lock mac-sim --label chirp-review-prepare -- "$SELF" _prepare ;;
  _prepare) prepare ;;
  record) shift; hub-lock mac-sim --label chirp-review-video -- "$SELF" _record "$@" ;;
  _record) shift; record "$@" ;;
  clean) clean ;;
  *) sed -n '2,20p' "$0"; exit 64 ;;
esac
