# SAFI — Test Report

All commands below were executed in this sandbox on 28 December 2026 against the working tree described in the audit report.

## Passed

1. `flutter analyze --no-fatal-infos`
   Result: exit 0. 0 warnings, 0 errors, 68 infos. (Infos are deprecation notices for `package:flutter/material.dart` and similar; CI treats warnings as failures and there are none.)

2. `flutter test`
   Result: 386 tests across 54 test files, all passing.

3. `node --test desktop/electron/url-validator.test.cjs`
   Result: 4 pass, 0 fail.

4. `kotlinc` over all 27 Kotlin sources in `com/safi/safi_app` with the Android 36 + Flutter engine + AndroidX classpath
   Result: compiles clean. Only pre-existing deprecation warnings (`createConfirmDeviceCredentialIntent`, `versionCode`).

## Not run — environment

5. Android release build (`flutter build apk --release`, Gradle).
   Blocked: no Android SDK, no Gradle, no `ANDROID_HOME` in this sandbox. Not replaced by an assumption.

6. Instrumented / device tests (MediaStore, ffmpeg mux, process kill, notification cancel).
   Blocked: no device or emulator. Every such finding is compile-verified and reasoned, and is listed as unverified in the audit report.

7. Live YouTube player endpoint.
   Blocked: `youtubei/v1/player` returns LOGIN_REQUIRED to every client from this network. `youtubei/v1/search` does work here and was measured (~700 ms for a 12-result first page), which is the only live network measurement in this report.

8. Performance benchmarks.
   Not produced. Without a device and a working player endpoint, any before/after number would be invented. The measurement plan is in `safi_device_test_plan.md`.

## Test coverage added or changed this round

- `test/subtitle_clean_test.dart` — HTML entities, `<c>` and `<00:00:00.000>` stripping, overlapping-cue trimming, duplicate merging, SRT writer format, `urlFor` with explicit `fmt`, `tlang` only when translatable, translated-label text, Arabic translation variants. 10 tests.
- `test/url_validator_test.dart` — 11 new rejection cases (IPv6 loopback, unspecified, ULA, link-local, site-local, documentation, IPv4-mapped in both shapes, CGNAT) and 3 new acceptance cases.
- `test/subtitle_payload_test.dart` — formats event does not reset the caption-checked state; checked stays checked; an event with tracks sets it.
- `test/innertube_test.dart` — `lockupViewModel` parsing with a Shorts item skipped; video-only `params` and visitorData propagation; ANDROID then ANDROID_VR client order; `isTranslatable` preserved.
- `test/queue_manager_test.dart` — limit 2 starts two and queues the third; clamping between 1 and 2.
- `test/download_phase_test.dart` — settings clamp to 2.
- `test/subtitle_choice_test.dart` — sidecar file name is `.srt`.
