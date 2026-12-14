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

## The 2026-12-14 takes on Jackson's iPhone (branch fix-2.0.0-review)

Four takes; stopped after the third failure (the lead's rule). None is the final video.

1. and 2. Failed in Chat: the keyboard went down mid-typing and came back up, and the Send
   tap landed while the composer slid, so nothing was sent (master's simulator run of
   2026-12-10 lost the field's focus at the same step). AirPods were on the phone. Test fix
   f18417c: wait for the composer to stop, tap Send, check the field emptied, one retry.
3. Passed (130.5 s, AirPods away, with the fix). Not usable: no Terms (this phone agreed to the
   Terms long ago, and an install keeps the app's data) and no Live Activity (the test never
   left the app). Fixes: a 5 s trip to the Home Screen during the demo (59d8dfc) and the
   debug-only `-freshTerms` launch flag (fb8a041; TermsTests pass in Debug and in Release,
   where the flag does nothing).
4. Failed at Share: our check-in question did appear (66 s in the video), but "Share for 15
   minutes" was tapped within about 3 s by something other than the test, which was still
   waiting to find the alert; the check-in went On and the test failed. Likely XCTest's
   implicit handling of alerts answering it while the test polled SpringBoard for iOS's
   location prompt (location is already allowed on this phone, so no iOS prompt came). Take 3
   passed the same step, so it is a race, not the app. The Live Activity step worked (the
   Dynamic Island showed the demo card) and Nearby showed Find, Block and Report.

Next take, if the lead wants one: wait for our question before looking for iOS's prompt
(check `app.alerts` first, then SpringBoard), so the two waits no longer overlap.

Take 5 (2026-12-14 18:19 ET) PASSED, 141.9 s, test 90bc4d1 (rewritten for one clean take:
every tap waits for a hittable element, iOS prompts answered by an interruption monitor or at
safe points, our check-in question waited for in the app only, Maya's menu closed by checked
taps; dry-run first on Shared iPhone Pro Max A, passed in 211 s). In the 139 s video: Live
Activity in the Dynamic Island 21-25 s, Find / Block / Report Maya 56-62 s, the check-in
question 68-74 s, Terms ("Before you start", I agree) 116-122 s, Big Birdhouse at $4.99
128-136 s. Before it goes anywhere: cut the first 3 s (Jackson's Mail inbox, with names and a
verification code) and blur the Home Screen at 20-25 s (his photos), keeping the Dynamic Island.
Copy on the VPS: /root/scratch/chirp/take5/take.mp4 (not in git).
