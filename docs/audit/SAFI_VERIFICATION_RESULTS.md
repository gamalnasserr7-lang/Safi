# SAFI — verification results

Every number below was produced by a command in this environment, on this working tree, at the time of
writing. Nothing is estimated. Where a check could not be run, it says so.

## Environment

- Flutter 3.50.x (`/tmp/f350/flutter/bin/flutter`), Dart from the same SDK.
- Kotlin compiler `kotlinc` with `android.jar` (platform 36), the Flutter embedding jar, the
  youtubedl-android / ffmpeg AAR class jars and the lifecycle jars on the classpath.
- No Android SDK, no keystore and no device in this environment, so no APK was built and nothing was installed.

## Commands and results

| Check | Command | Result |
|-------|---------|--------|
| Full Flutter suite | `flutter test` (in `android/`) | **475 tests, 475 passing, 0 failing, 0 skipped** |
| Analyzer | `flutter analyze --no-fatal-infos` | **0 warnings, 0 errors**, 76 info-level lints |
| Kotlin compile | `kotlinc -cp <android.jar, flutter.jar, aar jars, lifecycle jars> android/app/src/main/kotlin/com/safi/safi_app/*.kt` | **0 errors**, 29 classes produced |
| Workflow YAML parses | `python3 -c "import yaml; yaml.safe_load(...)"` on build/publish/ci | 3 files OK; jobs: build=[android, windows], publish=[web, links], ci=[checks] |
| Redaction, Kotlin | compiled harness calling `Redact.url` / `Redact.text` | signed params dropped, `v`/`itag` kept, `user:pass@` dropped, `Cookie: <redacted>` |
| Redaction, Dart | `flutter test test/redact_test.dart` | 6/6 |
| Release-artifact guard | `flutter test test/release_guard_test.dart` (runs `scripts/verify-release-artifacts.sh`) | 6/6, including four failure paths |
| Reconnect lifecycle | `flutter test test/reconnect_test.dart` | 10/10 |
| Playback route / download-path regression | `flutter test test/playback_route_test.dart` | 7/7, including "direct streaming never calls onPrepare" |
| Trace format | `flutter test test/play_trace_test.dart`, `test/discovery_trace_test.dart` | 5/5 and 4/4 |
| Archive integrity | `unzip -t` on the delivered archive | no errors |
| Archive rebuilds | extract to an empty dir, `flutter pub get`, analyze, full suite, kotlinc **from the extraction** | pub get OK, 0 warnings/0 errors, 475/475, 0 Kotlin errors |
| Archive vs tree | `diff -rq` on `lib`, `test`, Kotlin sources | no differences |

Test-count history for context: `docs/audit/` earlier reports 386 tests; the tree at the time of the first
build-72 archive had 441; it now has 475 (17 from the build-73 brief, 6 redaction, 6 release guard, 5 trace).
The count only ever grew; no test was removed or skipped.

## Not verified here, stated plainly

- **No physical device.** Nothing about playback, buffering, reconnection, downloads, MediaStore publication
  or the build-71 failure is verified on hardware. All of that is either unit-tested against fakes or
  compile-only.
- **No release build.** There is no Android SDK or signing keystore in this environment, so no APK was produced.
  The Gradle/AGP path is untouched by this pass but was not executed.
- **No CI run.** The workflow changes (F-01) are validated by parsing the YAML and by executing the guard script
  against fixtures; the real `build`/`publish` runs have not happened yet.
- **No desktop build or test.** `desktop/` was not modified and was not built here.
- **No performance numbers.** The quality, subtitle and playback traces exist and are unit-tested for format
  and monotonicity, but there is not a single real elapsed number yet. No before/after table exists, and none
  was invented.
- **Kotlin runtime behaviour.** The Kotlin changes compile; `libraryPool`/`libraryBusy` (F-03) and `Redact`
  (F-02, beyond the harness) are not exercised on a device.
