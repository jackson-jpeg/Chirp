# 2026-12-14: 2.0.0 resubmission prep (branch fix-2.0.0-review)

Apple rejected 2.0.0 (2.1 Information Needed: widgets, reviewed on iPad Air). The audit's patch
(8c962ca) is on `fix-2.0.0-review` with fixes since; nothing is merged to master. Rules for this
work (the lead): no upload, no App Store Connect writes, no deploy, never `ios ship` in any form
without Jackson's explicit OK.

## Done

- Branch head 7d664ec (pushed). On top of the patch: ModerationTests compile fix, the debug-only
  `-freshTerms` launch flag (fb8a041; TermsTests pass in Debug and Release, where the flag does
  nothing), and ReviewRecordingTests rebuilt for one clean take (90bc4d1: hittable waits,
  interruption monitor, check-in question waited for in the app only, Home Screen trip for the
  Live Activity, Terms required).
- ChirpCore 232/232, ChirpAppTests 4/4 (Debug and Release), build 0 errors 0 warnings.
- Five iPhone takes; take 5 passed (141.9 s). Causes of takes 1, 2 and 4 in docs/review-recording.md.
- Review copy made on the VPS: `/root/scratch/chirp/take5/take5-review.mp4` (136 s): first 3 s
  cut (Jackson's Mail inbox), Home Screen blurred 16.4-23.3 s with the Dynamic Island kept
  sharp, status bar back-link blurred throughout. Every second checked for personal info.
  Original `take.mp4` beside it, private. Nothing online. In the review copy: Live Activity
  17-21 s, Find / Block / Report Maya 53-58 s, check-in question 65-71 s, Terms 113-119 s, Big
  Birdhouse $4.99 125-132 s.
- docs/app-review/2.0.0.md: parts 1-3 NOT MET, 4-5 MET on the 2026-12-11 App Store Connect read-back.

## Incident

2026-12-14 22:30 UTC: `ios ship --help` ran a real ship (it ignores --help). altool was killed
before any build arrived; App Store Connect holds a buildUpload record 2.0.0 (202612141731)
AWAITING_UPLOAD. The lead tells Jackson; leave the record alone.

## Done later 2026-12-14

- Screenshots: all 7 retaken from ea3f6ef on Shared iPhone Pro Max A (AppStoreScreenshotsTests
  passed after the Maya's-menu fix, 1320x2868), at /root/scratch/chirp/shots/. 04 now shows
  Find, Block and Report Maya. Not uploaded.
- Review notes ready to paste: v2/REVIEW-NOTES-2.0.0.txt (a99a5a6), timestamps for the review
  copy, a [LINK] slot. 3,770 characters with a link (limit 4,000).
- Review check (app_review_check.py): NOT READY, parts 1-3 not marked MET, as expected until
  App Store Connect holds the new notes, video link and screenshots.
- Build of a99a5a6: refused by the Mac disk gate (under the 10 GB floor). ea3f6ef built clean
  in the screenshot run (0 errors, 0 warnings); a99a5a6 changes only the notes text file.

## Next (in order)

1. Jackson: approve the review copy video going online, the 7 screenshots, and the upload of
   both plus the notes (needs-you; the lead is relaying).
2. After his yes: the store build from the branch head (an archive is `ios ship`, his call),
   App Store Connect read-back, mark parts 1-3 MET, re-run the check and the auditor.

Local master has two unpushed docs commits (0c13694, 5d2f979: NEXT launch steps); expect a
NEXT.md conflict when the branch is merged.

## 2026-12-15 00:30 UTC (Jackson approved b7ace5c1: "Works")

Video online at chirpchirps.com/review/chirpchirps-2.0.0-review-9495e03c227f0306.mp4 (read
back, bytes match). Notes (with that link) and the 7 screenshots written to 2.0.0 and read back;
parts 1-3 MET, app_review_check passes. 2.0.0 still holds the old build 202612071800: the store
build is Inbox 13f75746, then attach, read back, resubmit item.

## 2026-12-15 00:40 UTC (Jackson approved 13f75746)

`ios ship chirp` (TestFlight only) from a1f841d: build 202612141929 uploaded, read back VALID
(e9813455). Attach dry run: 2.0.0 (REJECTED) still holds 202612071800. The submit gate blocked
even a dry run of resubmit-for-review.rb (needs the auditor PASS and --version 2.0.0, since
project.yml has 1.0.0 and 2.0.0). Next: auditor, re-read parts 4-5, one needs-you for attach +
resubmit. Nothing attached, nothing submitted.

## 2026-12-17 06:40 UTC: Jackson asked for a re-review before sending (f0188125, not approved)

Re-review (independent agent): low risk; two medium findings. (1) The 2.1 answer should also go
as a reply in App Review messages (Resolution Center; no API for it: Jackson pastes the WIDGETS
paragraph, REVIEW-NOTES lines 6-7). (2) The notes said texts and captions are screened, but only
Chat screened them: fixed in fccad85 (Live Activity line, Lock Screen alerts, live captions now
use TextScreen; LiveCardTests covers it). Store copy: "one more chirp", texts reach a locked
phone (check_store_copy OK; not yet in App Store Connect). Low, not done: Report's mailto has no
fallback when Mail has no account.
Proof so far: ChirpCore swift test 233/233 on the Mac. The app build could not run: the Mac's
CoreSimulator failed to load ("Unable to load simulator devices"), and Xcode Cloud's Tests
workflow refuses the branch (not associated; workflow settings are off limits).
Next: when the simulator works, `ios test chirp --only ChirpAppTests` (compiles the app), then a
new build needs Jackson's yes (it replaces 202612141929), part 5 copy upload and read-back,
auditor again, then the send item. f0188125 stays open as the lead asked.
Watchdog 15b9ca97: sang3r's watchdog runs the checker on /root/Chirp without --version
(app/api/foreman/watchdog/route.ts:169); the repo has project.yml 1.0.0 (1.x) and v2/project.yml
2.0.0, so no text in 2.0.0.md can clear it. Fix belongs in sang3r: pass the version the open
item names, as submit-gate.ts:121 does.
