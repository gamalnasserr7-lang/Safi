# SAFI — Final Release Readiness (personal testing build)

Status: **READY FOR DEVICE VALIDATION** as a personal testing build. **NOT READY FOR PUBLIC RELEASE** (licensing decision outstanding, zero device validation).

## What is verified

- Source tree inspected; all F1–F9 fixes present at the exact symbols (see `SAFI_FINAL_VERIFICATION.md`).
- analyze: 0 warnings / 0 errors / 68 infos.
- flutter test: 386 tests in 54 files, all green.
- desktop validator: 4 pass / 0 fail.
- Kotlin: 27 sources compile clean.
- Project ZIP built and verified: 291 files, includes every source and configuration file, no keystore, no caches, no `local.properties`, no `node_modules`.

## APK: BLOCKED here

Missing prerequisites in this environment, stated exactly:
- Android SDK (platform 36 + build-tools with `aapt2`, `d8`, `apksigner`) — absent, and no `ANDROID_HOME`/`ANDROID_SDK_ROOT`.
- Gradle distribution — absent; the wrapper would have to download it, which needs network access this sandbox does not give to Gradle.
- The release keystore — deliberately absent; it lives in CI secrets and must never be copied into a sandbox or a report.
No debug APK was produced and none is offered as a stand-in. A UI-only or debug build would not install over the existing app with the same identity and would misrepresent the deliverable.

## The CI procedure that produces the APK (already wired)

Push to `main` (or run the `build` workflow manually):
1. `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter build apk --release --target-platform android-arm64 --build-number=${{ github.run_number }}`.
2. If the engine fails to compile, CI rebuilds a UI-only APK **and then fails the run** ("Refuse to publish a build without the engine"), so a fallback can never be released.
3. CI re-signs with the release keystore from secrets via `apksigner` and verifies the fingerprint against the keystore; mismatch fails the run.
4. The APK is uploaded as an artifact and attached to the release for `v*` tags.

Expected result of the next build: versionCode = run number (> 69), same applicationId `com.safi.safi_app`, same certificate `1E:DC:D9:9E:…:D2:E0:CF`, engine present (`libpython.zip.so`, `libffmpeg.zip.so`, `res/raw/ytdlp` inside the APK).

## Update installation safety

- applicationId unchanged: `com.safi.safi_app`.
- Signing identity: CI uses the same release keystore that signed build 69, verified by fingerprint on every run, so an in-place update installs without uninstalling.
- versionCode: source now `1.0.0+70`; CI overrides with the run number, which is always higher than 69.
- Complete engine-enabled build: the ui-only path cannot be published.
- Do not uninstall the old app. An in-place install keeps downloads history, settings and files. If the certificate check fails at install time (only possible if the keystore changed), Android refuses the update and the old app stays intact — that is the safe failure mode, and the fix is to re-sign, not to uninstall.

## Approvals still needed

1. Licensing option A or B (`SAFI_LICENSE_STATUS.md`).
2. Playback retry on a rejected signed URL.
3. URL redaction in diagnostics.
