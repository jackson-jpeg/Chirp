# App Review screen recording (rule part 2)

The video App Review gets: Jackson's real iPhone, played by XCUITest from launch through Demo
Mode and the Big Birdhouse sheet, recorded by `ios test --record-screen` (as PlotSlop 1.2 was,
2026-12-07). The test is `v2/App/UITests/ReviewRecordingTests.swift`; it skips unless
`REVIEW_RECORDING=1`, so Xcode Cloud's Tests run never plays it.

(A first port of Crease Cracker's TestFlight-install kit, `review-recorder/` and
`scripts/review_video.sh`, was replaced the same day: it drove xcodebuild outside `ios`, which the
foreman's rules forbid. The phone runs a build of the same commit as the TestFlight build instead.)

## The flow (what the video shows)

Launch on Welcome (`-onboarded NO`), "Try it with pretend friends", Talk while Maya talks, Chat
(a text, "Heard by"), Nearby (Maya's Find and Block), Share (on a fresh install iOS's location
prompt, allowed, Stop, Share again for our question, "Not now"), Roll call, "Leave demo" back to
Welcome, "Start a birdhouse" ("Ski trip"), Make your bird, Teal (locked), the Big Birdhouse sheet
with Restore purchase, "Not now". Nothing is bought (Big Birdhouse has no country availability
yet). Each step prints `MARK <name> <unix time>` in the log, to trim by. About two and a half
minutes.

## Commands

Rehearsal (Shared iPhone Pro Max A, takes mac-sim):

    IOS_TEST_RESULT_BUNDLE=/Users/jackson/agent-scratch/<session>/rec/review.xcresult \
      ios test chirp --record-screen --only ChirpUITests/ReviewRecordingTests --env REVIEW_RECORDING=1

(The bundle path is a Mac path written out in full: a `~` there expands on the VPS to /root,
and the bundle is lost, as on 2026-12-14.)

The take, in the lead's batched plug-in sitting (Jackson's iPhone plugged in and unlocked): the
same line with `--device`. Then on the Mac, one tool per ssh call:
`xcrun xcresulttool export attachments --path <bundle> --output-path <dir>`, copy the video to
the VPS, trim by the MARK lines, delete the Mac folder and the bundle.

## Hosting

chirpchirps.com is served from `/root/chirpchirps-site`, which `site-deploy/deploy.sh` replaces
with `rsync --delete`, so videos live beside it in `/srv/chirpchirps/review/`, served by
`location ^~ /review/` in `site-deploy/nginx.conf` (live from the next `bash site-deploy/deploy.sh`).
Read the URL back (200, video/mp4) before pasting it into part 1 and part 2.
