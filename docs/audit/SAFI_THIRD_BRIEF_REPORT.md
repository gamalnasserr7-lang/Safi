# SAFI — third engineering brief: what changed and what is verified

Baseline: build 77 (commit 65331bfc). Everything below is in the working tree; nothing is pushed.
Flutter project root is `android/`; its Android platform folder is `android/android/` (that is why the
Kotlin sources live under `android/android/app/src/main/kotlin/com/safi/safi_app/`).

## Root causes found (verified in code, with the deciding line)

1. **Video loss during subtitle muxing.** `muxSubtitleInto` did `if (!video.delete() || !temp.renameTo(video))`
   (YtdlpPlugin.kt:399). If the delete succeeded and the rename failed, the original was gone and the temp
   file was deleted on the next line: both files lost.
2. **Probe executor starvation.** `probePool` was `newFixedThreadPool(2)` and ran *both* the orchestration
   (`probePool.execute { ... probe ... }`) and the actual engine call (`attemptWithDeadline` → `probePool.submit`),
   which then blocked on `future.get(budget)`. Two concurrent probes occupy both workers waiting for work queued
   behind them. Cancellation (`cancelProbe`, `killJob`) also ran on that pool, so cancel requests queued behind
   the work they were meant to cancel.
3. **FFmpeg readiness vs execution mismatch.** `ffmpegReady()` accepted `nativeLibraryDir/libffmpeg.so`, while
   `ffmpegBinary()` only looked in `packages/ffmpeg/usr/bin`, which the ffmpeg package never creates (it unpacks
   `usr/lib` only). `muxSubtitleInto` therefore always returned null: subtitle embedding could never run.
4. **Probe budgets were declared but not applied.** `probeFirstBudgetMs = 9_000L` was unused; the first attempt
   received the whole 28 s ceiling and the fallback added 14 s on top with no upper bound.
5. **Shared probe process id.** A single `activeProbeId` was reused by every concurrent probe, and starting a
   probe killed the previous one, so cancelling or starting one probe could kill unrelated work.
6. **Diagnostics lost attempt detail.** The final summary overwrote the per-attempt history.
7. **`RESOLVE_END` logged `ms: 0`** — a hardcoded value, not a measurement.
8. **Facebook captions were discarded.** The probe sent `UNSUPPORTED_PROVIDER` and an empty list for every
   non-YouTube source, throwing away the `subtitles` / `automatic_captions` the extractor already returned.
9. **MediaStore copy verification accepted an unknown size** (`written == null || written >= source.length()`),
   so an unverifiable copy could be marked complete and the source deleted.

## Fixes

| Area | File / symbol | Change |
| --- | --- | --- |
| Muxing safety | `SafeReplace.kt` (new), used by `YtdlpPlugin.muxSubtitleInto` | Move the original to `<name>.orig`, move the new file into place, roll back on any failure, verify the new file exists and is non-empty, only then delete the backup. If rollback itself fails the backup is kept and its path is reported. |
| Probe execution | `YtdlpPlugin.enginePool` (6), `cancelPool` (1) | Engine calls run on a separate pool from orchestration; cancellation runs on its own thread. |
| Probe ids | `activeProbeIds`, `startProbe()`, `finishProbe()`, `attemptWithDeadline(id=...)` | One id per probe session, passed explicitly; no automatic killing of the previous probe; cancel targets live probe sessions only. |
| Probe budgets | `ProbeBudget.kt` (new) + `resolveFast` | Total 28 s, first 20 s, fallback `min(14 s, remaining)`, slow failure (≥12 s) skips the fallback, partial results still retry. |
| FFmpeg | `ffmpegBinary()`, `ffmpegReady()`, `prepareFfmpeg()` | Single source of truth: the executable (`nativeLibraryDir/libffmpeg.so`, then library path, then legacy `usr/bin`), with `setExecutable` fallback. Readiness == "muxing can execute". |
| Diagnostics | `probeHistory`, `recordAttempt()`, `probeHistoryText()`, `diagnostics()`, `exportDiagnostics()` | Bounded 20-entry attempt history (client, ms, outcome, redacted reason) kept separate from the summary and included in the exported report; ffmpeg path included. |
| Timing | `lib/app.dart` `_playMedia`, `_resolvePlayTarget` | `RESOLVE_END.ms` is measured, not hardcoded. |
| Facebook captions | `YtdlpPlugin.probe()` | Non-YouTube sources read `subtitles` / `automatic_captions` from the same extraction and emit `AVAILABLE` / `CONFIRMED_NONE` / `UNKNOWN_PROVIDER`. No extra process. |
| MediaStore | `MediaStoreSaver.copyInto`, `writtenSize`, `countBytes` | Size from fd, else the SIZE column, else a real read-back byte count; unknown size is no longer success. |

## Tests added

* `android/android/app/src/test/kotlin/com/safi/safi_app/SafeReplaceTest.kt` — 5 JUnit cases: success, failed
  rename (original keeps its bytes), original that cannot be moved, zero-sized output, failed rollback keeps the
  backup and reports it.
* `android/android/app/src/test/kotlin/com/safi/safi_app/ProbeBudgetTest.kt` — 5 JUnit cases: first budget cap,
  fallback capped by the remainder, no retry after a slow failure, no retry on success/exhausted budget, total
  fits inside the sheet timer.
* `android/test/facebook_captions_test.dart` — 3 Flutter cases: Facebook track payload → tracks (auto flag kept),
  empty payload is a final answer with the "no subtitles for this video" sentence, available tracks reach the UI.

Both JUnit suites run under JUnit 4.13.2 and pass (10 tests). They are wired into `.github/workflows/build.yml`
as a step that runs `./gradlew :app:testDebugUnitTest` after the APK build and before signing/upload, so a red
test blocks a release.

## Verified locally

* `flutter analyze --no-fatal-infos`: 76 issues, all `info`; 0 warnings, 0 errors.
* `flutter test`: 502/502 passing.
* Kotlin: 34 classes compile with kotlinc, 0 errors.
* JUnit: `OK (10 tests)`.

## Not verified here (and why)

* **The Gradle test wiring has never run in CI.** No Android SDK or Gradle is available in this environment, so
  `./gradlew :app:testDebugUnitTest` is unproven until a real run. It may also need to download a Gradle
  distribution on a cold runner, which can be slow.
* **No Android release build and no device run.** Device behaviour (muxing on a real file, MediaStore on a real
  device, Facebook captions on a real video) is not validated.
* **No performance measurement.** No before/after timings are claimed. The app now records real numbers
  (`probeTimings`, the new attempt history, real `RESOLVE_END.ms`); they need one run on a device.
* **Facebook caption support is code-complete but unproven against live Facebook.** In this sandbox yt-dlp on a
  public Facebook video reported "has no automatic captions / has no subtitles", so a positive path could not be
  observed.

## Ready for device validation?

The muxing, ffmpeg, budget, id, diagnostics and MediaStore changes are ready for device validation. Facebook
captions need a real video that exposes captions. The CI test wiring needs one real run before it can be trusted.
