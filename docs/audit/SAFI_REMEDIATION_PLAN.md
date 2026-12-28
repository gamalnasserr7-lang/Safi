# SAFI — remediation plan

Ordered by risk. "Fixed" means the change is in this working tree and the listed tests pass. Nothing is
committed or pushed.

## Already fixed in this pass

| # | Finding | Files | Regression test | Risk of the change |
|---|---------|-------|-----------------|--------------------|
| 1 | F-01 UI-only APK cannot be uploaded or published | `.github/workflows/build.yml`, `.github/workflows/publish.yml`, `scripts/verify-release-artifacts.sh` | `android/test/release_guard_test.dart` (6) | Low: the full-engine path is unchanged; only the failure path now fails earlier. |
| 2 | F-02 URL/credential redaction in diagnostics | `android/android/app/src/main/kotlin/com/safi/safi_app/Redact.kt`, `YtdlpPlugin.kt`, `android/lib/services/redact.dart`, `admin_screen.dart` | `android/test/redact_test.dart` (6) + compiled Kotlin harness | Low: diagnostics only; no behaviour change to downloads. Redaction keeps host, path, `v`, `itag`. |
| 3 | F-03 probe-thread starvation from the library fallback | `YtdlpPlugin.kt` (`libraryPool`, `libraryBusy`, `libraryInfoWithDeadline`) | Compile only | Medium-low: a second concurrent fallback now returns "no answer" instead of queueing. |
| 4 | F-04 `HttpClient` leak in `_pickTrack` | `android/lib/screens/player_screen.dart` | Suite (no dedicated test; the path needs a real controller) | Low. |
| 5 | F-05 stale player controls | `player_screen.dart` (`_startCueTicker`) | Suite | Low: 4 rebuilds/s of the player screen. |
| 6 | F-12 archive layout | packaging only | Extraction + full verification | None to the app. |

## Next, in this order, each needing its own measurement

1. **F-06 — start InnerTube and the engine probe together.** `app.dart` `_probeOnce`. Publish the fast
   metadata when it lands, keep the merge order, keep the `_probe` dedupe key. Gate: `QUALITY_METADATA_READY`
   to `QUALITY_FORMATS_READY` delta must shrink, with no increase in failed probes. Risk: a late InnerTube
   response overwriting engine results — the merge in `mergeSubtitleSources` must be re-checked.
2. **F-07 — one probe per video.** Change the `_probe` key so that `openSheet`/`playNow` no longer split the
   in-flight entry, and let the second caller reuse the first future. Gate: `cache=inflight` lines appear where
   two requests currently run; format counts identical.
3. **F-08 — decide the caption window.** Either keep 25 s or shorten it; measure `SUBTITLE_OPTIONS_READY` first.
4. **F-13 — device diagnosis.** Read the `probe timings`, `last stage` and `play trace` from his report, then fix
   the actual cause. No code change before that.
5. **F-11 — decide `youtube_chrome_hide.dart`.** Keep or delete, explicitly.
6. **F-15 — licensing.** Third-party notices and an in-app licences screen. Owner decision; not started.
7. **F-14 — lint noise.** Optional cleanup; must not introduce a warning.

## Dependencies between fixes

- F-06 and F-07 touch the same method (`_probeOnce`/`_probe`). Do them together, behind the existing traces.
- F-13's diagnosis may change the priority of F-03's residual (killing the `getInfo` process), because that
  residual is only worth a structural change if it is what actually happens on his phone.
- F-01 and F-02 are independent of everything else and are already done.

## Owner decisions required

1. Whether to fork `video_player_android` for a real first-frame metric (F-09). Cost: a pinned git dependency
   plus plugin updates. Recommendation: not worth it for one metric.
2. Whether to remove the committed build outputs (F-10).
3. Whether `youtube_chrome_hide.dart` stays (F-11).
4. Licensing and notices (F-15).
5. Whether to accept the 25 s caption window (F-08).
