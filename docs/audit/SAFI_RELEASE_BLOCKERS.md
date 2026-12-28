# SAFI — release blockers

Only genuine blockers, each with a pass/fail criterion. Anything not listed here is an improvement, not a
blocker.

## B-1 — The engine fails on the user's device (build 71). FAIL today.

- Evidence: build 71 opens the quality sheet with the fast-path title and never receives format rows; search
  times out. The probe/formats code is identical between builds 70 and 71.
- Pass criterion: one report from his device where `QUALITY_FORMATS_READY formats=<n>` appears with n > 0 and
  the quality rows render, **or** a trace that names the failing stage and a fix that makes it pass.
- Owner: engineering, with one report text from him.

## B-2 — Distribution licensing. FAIL today.

- Evidence: GPLv3 dependencies (`youtubedl-android`, the FFmpeg build) with missing third-party notices and no
  in-app licence screen (`docs/audit/SAFI_LICENSE_STATUS.md`).
- Pass criterion: notices bundled and reachable in the app, plus the owner's written decision on distribution.
- Owner: the user. Not an engineering decision.

## B-3 — The archive must overlay the repository correctly. PASS after the layout fix.

- Evidence: the earlier archives put the Flutter project at the archive root while the repository keeps it under
  `android/` (F-12).
- Pass criterion: overlay on a scratch clone leaves `git status` showing only modifications to tracked files
  plus new files, and `android/pubspec.yaml` reads `1.0.0+72`.
- Owner: engineering; verified by the extraction checks in `SAFI_VERIFICATION_RESULTS.md`.

## B-4 — A green CI run with the new guards. NOT YET RUN.

- Pass criterion: one `build` run that produces `safi-apk-full` with `apk-mode.txt=full`, and one `publish` run
  whose artifact check passes. A forced failure must produce no published artifact.
- Owner: engineering, after the push.

## B-5 — Device validation of the new playback path. NOT DONE.

- Pass criterion: on his phone, one direct-stream playback that starts without any download, and one
  network drop that either recovers or ends with the plain message (no crash, no second audio track).
- Owner: the user, with the steps already sent.

## Not blockers, for the record

- No true first-frame metric (F-09): a measurement gap, not a release blocker.
- 76 info-level lints (F-14).
- Committed build outputs (F-10).
- `youtube_chrome_hide.dart` (F-11) — dead code in this tree, harmless while it stays.
