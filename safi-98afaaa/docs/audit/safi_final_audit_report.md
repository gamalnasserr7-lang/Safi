# SAFI — Final Audit Report

Repo: gamalnasserr7-lang/Safi
Baseline: upstream commit 5107526560 (build 69), plus an uncommitted working set. Local git history d1c11b6 is not upstream and was not treated as such. Nothing was pushed, reset, zipped or released.
Date: 28 December 2026.

## 1. Architecture as it stands

Three layers, no backend:
- Flutter (`android/lib`): UI, queue, history, settings, subtitle orchestration. Talks to native only through one MethodChannel (`safi`) and one EventChannel (`safi/events`).
- Kotlin (`YtdlpPlugin` + helpers): probe/search/download via youtubedl-android 0.18.1, MediaStore publication, crash log, update check.
- InnerTube client (`lib/services/innertube.dart`): direct YouTube JSON endpoints for fast search and for the video card plus caption tracks, with the engine as fallback.
- Desktop: Electron shell sharing the same URL-validation rules.

Concurrency: `worker` (1, settings/init), `searchWorker` (1), `probePool` (2), `downloadPool` (2), `captionPool` (2, added this round). Caches: Kotlin probe cache (30 min, 20 entries), InnerTube cache (10 min, 40 entries).

## 2. Severity-ranked findings

### Critical

C1 — MediaStore could delete a finished download (fixed, previous round).
`MediaStoreSaver.publish` / `publishText`. The copy was `resolver.openOutputStream(uri)?.use { … }`; a null stream skipped the copy silently, then the row was marked complete, the display name read, and the source deleted. User sees "done", no file, source gone. Fix: `copyInto` verifies stream, exceptions and written size; on failure the incomplete row is deleted and the file is kept in app storage. Regression: covered by the publication-failure paths in the Dart tests; device confirmation still required.

### High

H1 — Probe timeout did not stop the extraction process (fixed).
`attemptWithDeadline`. `future.cancel(true)` interrupted the thread only; Python kept running and spending data. Fix: per-attempt id into `YoutubeDL.execute(request, id)`; timeout calls `destroyProcessById(id)`; new probe kills the previous probe (latest-wins); ids namespaced `probe_`/`dl_`.

H2 — Unbounded library fallback (fixed).
`libraryInfoWithDeadline` new. `getInfo()` had no deadline and could hang the sheet past every configured budget. Now bounded at 12 s on the probe pool; cannot be killed by id (documented).

H3 — A formats update could mark subtitle discovery complete (fixed).
`models.dart mergeFormatsEvent`. New `MediaInfo` omitted `captionsChecked`, taking the default `true`, so an ordinary formats event could make the sheet say the video has no subtitles. Fix: preserve, or set true only when the event carries tracks. Test: `test/subtitle_payload_test.dart`.

H4 — Raw thread per caption probe (fixed this round).
`YtdlpPlugin.fetchCaptionsInBackground`. Every probe spawned a `Thread` running Python for up to the caption budget; rapid taps stacked them. Fix: `captionPool` (2) + `captionJobs` dedupe by resolved URL.

H5 — GPLv3 distribution obligation not addressed (open, needs a decision).
`android/app/build.gradle.kts` pulls `io.github.junkfood02.youtubedl-android:library:0.18.1` and `:ffmpeg:0.18.1`. That project's LICENSE is GPL-3.0 (fetched today). yt-dlp itself is public domain. Shipping the APK publicly therefore carries GPLv3 obligations: license text, statement of changes, and corresponding source availability; the FFmpeg binaries' build configuration (LGPL vs GPL) must be confirmed from the AAR. The app currently ships no LICENSE/NOTICE and no in-app license screen. Not changed: choosing a distribution license is the owner's decision.

### Medium

M1 — Slow probe blocked the queue (fixed). `probe` ran on the single-thread `worker`; a second video waited for the first. Now on `probePool` with latest-wins.
M2 — IPv6 private ranges and carrier NAT missing (fixed). `UrlValidator.kt`, `url_validator.dart`, `url-validator.cjs`: fc00::/7, fe80::/10, fec0::/10, ::, 2001:db8::/32, hex-mapped IPv4 and 100.64/10 now rejected; unparseable addresses rejected. Tests: 14 new Dart cases, desktop 4/4.
M3 — Cancelled download could still publish (fixed). Pre-publication `stoppedJobs` check emits the stop reason and publishes nothing.
M4 — Queue cap disagreed with the engine cap (fixed). `QueueManager.maxLimit = 2`, settings offer 1–2, persisted values clamp to 2.
M5 — Stale signed playback URL (open, UI impact). Direct play uses `playUrl` from a probe up to 30 min old; on failure the player dead-ends. Proposed: one re-probe and retry on an actual rejection. Needs approval because it changes what the user sees.
M6 — Redirect hops inside yt-dlp not validated per hop (open). Initial URL and resolved `webpage_url` are checked; intermediate hops are not. Stated, not hidden.

### Low / Informational

L1 — Diagnostics include the requested URL (open; local file, user-exported). Proposed redaction of query parameters.
L2 — `getInfo` fallback cannot be killed by id (bounded only).
L3 — `infoCache` eviction is wholesale above 20 entries rather than LRU. Bounded; no defect observed.
L4 — 54 `catch (t: Throwable)` blocks in Kotlin were sampled: each either falls back deliberately or records into `lastProbeReport`; none hides a download or publication failure.

### Verified as already correct (do not re-flag)

- CI cannot publish a UI-only APK: `build.yml`, step "Refuse to publish a build without the engine" fails the run for `steps.mode.outputs.suffix == 'ui-only'`.
- Update integrity: `UpdateDownloadService` verifies package name and compares signing certificates with the installed app.
- Progressive metadata: `innertube.dart` (Stage A) + `_probeOnce` draft + `SheetSkeleton` + in-place updates; the sheet never closes to enrich.
- Search: InnerTube first with continuation, generation guard, engine fallback, no per-result format extraction.
- Subtitle state model: `checkingSubtitles`, `captionsTimedOut`, `subtitleProblem`, `captionsChecked`, manual-vs-auto, VTT/JSON3 parse, SRT output, entity and tag cleaning, cue normalisation.
- MediaStore placement: sidecars via `MediaStore.Downloads` with the video's `RELATIVE_PATH`, stem from the resolved display name.
- URL safety mirrors: three implementations with the same rules and mirrored tests.

## 3. Test evidence

See `safi_test_report.md`. Summary: analyze 0 warnings / 0 errors (68 infos); flutter test 386 tests in 54 files, all passing; desktop validator 4 pass / 0 fail; Kotlin compiles clean over 27 files.

## 4. Remaining risks

1. GPLv3 obligations unresolved (H5) — blocks public release until decided.
2. No Android release build or device run in this environment: every Kotlin fix is compile-verified and reasoned, not observed on hardware.
3. No live player endpoint from this network: the ANDROID/ANDROID_VR path and caption tracks are unproven against real YouTube responses.
4. Redirect hops inside the engine remain uninspected (M6).
5. No benchmark numbers exist; none were invented.

## 5. Recommendation

CONDITIONALLY READY FOR DEVICE VALIDATION. Not ready for public release while H5 is unresolved and while the fixes in this round have never run on a device. See `safi_release_readiness.md`.
