# SAFI — Release Readiness

Status: **CONDITIONALLY READY FOR DEVICE VALIDATION**. Not ready for public release.

## Why not ready for release

1. Licensing (High, open). The app links `youtubedl-android` 0.18.1, which is GPL-3.0. Public distribution therefore requires GPLv3 compliance: license text, statement of changes, and corresponding source availability. There is no LICENSE/NOTICE file and no in-app license screen today. The bundled FFmpeg build configuration must be confirmed. This is an owner decision; no code was changed for it.
2. No device validation. Every Kotlin change in this round (process kill on timeout, MediaStore copy verification, caption pool, cancel-before-publish, ffmpeg mux) is compile-verified only.
3. No Android release build was produced here: no SDK in this environment.
4. The player endpoint could not be reached from this network, so the ANDROID/ANDROID_VR path and caption tracks are unproven against real responses.

## What is solid

- Automated: analyze clean (0 warnings, 0 errors), 386 Flutter tests green, desktop validator 4/4, Kotlin compiles.
- Data-loss path in MediaStore is closed in code and guarded by a verified copy.
- Cancellation reaches the real process for downloads and probes; ids are namespaced.
- Subtitle state cannot be flipped to "none" by an unrelated formats update (regression test).
- URL validation is consistent across the three platforms and covers IPv6 and carrier NAT; redirect resolution is checked at probe and at download start.
- CI refuses to publish a build without the download engine, and update installation verifies the signing certificate.

## To move to READY FOR DEVICE VALIDATION → READY FOR RELEASE

1. Decide the licensing path (ship GPLv3 notice + source offer, or change engine dependency — the second has functional cost).
2. Build the APK in CI and run the device plan: sections A, B, D at minimum.
3. Approve or reject the two proposed changes: playback retry on a rejected signed URL, and URL redaction in diagnostics.
4. Record the benchmark numbers on a real device (plan section G) if a before/after claim is ever wanted.

## Rollback

Every change is in the working tree; the patch file `safi-changes-2026-12-28.patch` is the complete diff against the local baseline. Nothing was committed or pushed, so reverting is a checkout away.
