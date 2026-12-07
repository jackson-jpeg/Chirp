# App Review screen recording (rule part 2)

The video App Review gets: Jackson's real iPhone, played by XCUITest from launch through
Demo Mode and the Big Birdhouse sheet, recorded on the Mac. Ported from Crease Cracker's kit
(2026-12-07). Not yet run: it needs Jackson's iPhone plugged into the Mac.

- `review-recorder/`: a host app and `ReviewFlowTests` (bundle ids
  `com.jacksonmsanger.chirpchirp.reviewrecorder(.uitests)`). The test drives the INSTALLED
  ChirpChirps by bundle id; it never builds the app. `phonerec/` is PhoneRec.app, which records
  the phone's screen on the Mac (AVFoundation, as QuickTime's movie recording does).
- `scripts/review_video.sh`: every step, from the VPS. Every Mac step is one tool per ssh call;
  all Mac files live in `~/chirp-review/` (never `~/Downloads`); `prepare`, `record` and
  `rehearse` take the `mac-sim` lock themselves.

## The flow (what the video shows)

Launch on Welcome (`-onboarded NO`), "Try it with pretend friends", Talk while Maya talks, Chat
(a text, "Heard by"), Nearby (Maya's Find and Block), Share (on a fresh install iOS's location
prompt, allowed, Stop, Share again for our question, "Not now"), Roll call, "Leave demo" back to
Welcome, "Start a birdhouse" ("Ski trip"), Make your bird, Teal (locked), the Big Birdhouse sheet
with Restore purchase, "Not now". Nothing is bought (Big Birdhouse has no country availability
yet). MARK lines in the log time every step; the script trims from 1 s before `launch` to 1 s
after `end`. About two and a half minutes.

## Commands

Offline check, any time: `bash scripts/review_video.sh selftest`

On the day, with the iPhone plugged in and unlocked:

1. `bash scripts/review_video.sh check`: prints the phone's id (iOS 26.0 or later, Developer
   Mode on, wired) and whether chirpchirps.com/review/ is live.
2. `bash scripts/review_video.sh rehearse`: the same flow on "Shared iPhone Pro Max A" with the
   app built from `/root/Chirp` (after `san sync chirp`); video in `build/review-rehearsal/`.
   Cleans up after itself (apps uninstalled, simulator shut down, build folders deleted).
3. `bash scripts/review_video.sh prepare`: builds PhoneRec.app and the test runner for the phone,
   signed with the sanger-ci keychain identity and the team's wildcard profile (as Crease
   Cracker). `record` runs it again by itself when the recorder's sources changed.
4. `bash scripts/review_video.sh record "2.0.0 (<build>)"`: installs that build from TestFlight,
   records, trims, puts the file in `/srv/chirpchirps/review/`, checks it online and prints
   `VIDEO https://chirpchirps.com/review/chirpchirps-2.0.0-<random>.mp4`.
   `REVIEW_SKIP_TESTFLIGHT=1` when the build is already on the phone.
5. `bash scripts/review_video.sh clean`: deletes `~/chirp-review` on the Mac once the take is good.

## Hosting

chirpchirps.com is served from `/root/chirpchirps-site`, which `site-deploy/deploy.sh` replaces
with `rsync --delete`, so videos live beside it in `/srv/chirpchirps/review/`, served by
`location ^~ /review/` in `site-deploy/nginx.conf`. That location goes live with the next
`bash site-deploy/deploy.sh`. Until then `record` keeps the video in `/srv/chirpchirps/review/`,
prints where it is, and stops; after the deploy, `bash scripts/review_video.sh verify <file>`
checks it (200 video/mp4, byte ranges, faststart, over 60 s).

## First time on the Mac

macOS asks once for PhoneRec's camera access (the phone's screen counts as a camera): click Allow
on the Mac, or System Settings > Privacy & Security > Camera > PhoneRec. `record` stops before
playing anything if PhoneRec is not recording. Watch the trimmed video before using it: cut the
first seconds if XCTest's passcode prompt or the home screen shows.
