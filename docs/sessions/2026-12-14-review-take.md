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

## Next (in order)

1. Screenshots: retake with AppStoreScreenshotsTests on Shared iPhone Pro Max A (04, Maya's menu,
   now has Report); compare all 7 to the 12-08 set; Jackson approves before any upload.
2. Review notes: v2/REVIEW-NOTES-2.0.0.txt with the new video's timestamps and a link slot
   (the video goes online only with Jackson's OK).
3. Build from the branch head (not `ios ship`; ask the lead how) and run the review-gate auditor.

Local master has two unpushed docs commits (0c13694, 5d2f979: NEXT launch steps); expect a
NEXT.md conflict when the branch is merged.
