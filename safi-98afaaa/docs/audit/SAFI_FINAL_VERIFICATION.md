# SAFI — Final Verification

Tree inspected: extracted working copy of `android/` (plus `desktop/`, `.github/`, docs) on top of upstream `5107526560`. Local history `d1c11b6`. Date: 28 December 2026. Nothing pushed, committed or released.

Every item below was checked in the actual source by grepping the specific code that implements it, and then by running the suite. Status vocabulary: VERIFIED (present in source and exercised by tests where possible), PASSED (an executed command), FAILED, BLOCKED (cannot be executed here), REQUIRES OWNER APPROVAL.

## F1 — MediaStore safety: VERIFIED

`MediaStoreSaver.kt` contains `copyInto` (3 references: definition + both call sites). Behaviour read from source: null stream returns false; exceptions return false; written size compared against `source.length()`; on false the row is deleted and the file is kept via `keepInAppStorage` (with `isAudio` preserved in `publish`); the source is deleted only after a verified copy; sidecar name comes from the video's resolved stem (`publishText(videoStem)`).
Not device-tested. BLOCKED for hardware confirmation.

## F2–F5 — Probe and process management: VERIFIED

- Namespaced ids: `"probe_"` (3 occurrences) and `"dl_"` (9 occurrences) in `YtdlpPlugin.kt`.
- Real termination on timeout: `destroyProcessById` (6 references), called from `attemptWithDeadline` on timeout and from `startProbe` for the previous probe.
- Latest-wins probe: `startProbe()` kills the previous id before starting.
- Bounded library fallback: `libraryInfoWithDeadline` (2 references: definition + call), 12 s cap.
- Probe isolation: probes run on `probePool` (fixed 2), downloads on `downloadPool` (2), search on `searchWorker`, settings on `worker`.
- Caption pool and dedupe: `captionPool` (2 references: definition + execute), `captionJobs` set keyed by resolved URL; no raw `Thread` construction remains.
BLOCKED for on-device confirmation of process death.

## F6 — URL security: VERIFIED

`isLocalOrPrivateV6` present in both `UrlValidator.kt` and `url_validator.dart` (2 references each), `expandV6` in `url-validator.cjs` (2 references). Rules covered: http/https only, control characters, leading dash, localhost, IPv4 loopback/private/link-local/CGNAT, IPv6 loopback/unspecified/ULA/link-local/site-local/documentation, IPv4-mapped in dotted and hex forms, unparseable addresses rejected, blocked-host list with subdomain matching.
Resolved-URL checks: probe validates `webpage_url`; the download job re-validates the cached resolved URL.
PASSED: Dart validator tests (53 cases incl. 14 IPv6), desktop 4/4.
Known limitation: intermediate redirect hops inside yt-dlp are not inspected. Not claimed otherwise.

## F7 — Cancellation: VERIFIED (pre-publication), BLOCKED (process death)

`stoppedJobs[jobId]?.let { … }` guard immediately before publication: emits the stop reason, forgets the job, stops the service, publishes nothing. Cancellation during extraction/download is checked at each stage. Process death is best-effort and untested on hardware — not claimed.

## F8 — Concurrency: VERIFIED

`QueueManager.maxLimit = 2`, `_pickConcurrency` offers 1 and 2, `AppSettings.fromJson` clamps to 2, Kotlin `MAX_PARALLEL_DOWNLOADS = 2`, `downloadPool` built from it. PASSED: queue tests and settings clamp tests.

## F9 — Subtitle responsiveness: VERIFIED

`_setSubtitles` fills the list from known tracks and sets `checkingSubtitles = false` immediately; `_refineLanguages` refines in the background without touching the selection. The waiting overlay only runs when nothing is known.
Additional subtitle items, all present in `subtitles.dart` / `format_sheet.dart`: manual vs automatic (`kind == "asr"`), Arabic translated variants (`withArabicTranslations`), VTT and JSON3 parsing (`parseVtt`, `parseJson3`), SRT output (`cuesToSrt`), embedded mux (`muxSubtitleInto` in Kotlin), sidecar fallback when muxing fails, stem naming from the resolved video name, and the three distinct states (no captions / timed out / request failed) via `captionsChecked`, `captionsTimedOut`, `subtitleProblem`.
PASSED: `subtitle_clean_test.dart` (10 tests), `subtitle_payload_test.dart`, `subtitle_choice_test.dart`.
BLOCKED: muxing and MediaStore naming on hardware.

## Test suite re-run (this tree, after the version bump and README edit)

- `flutter analyze --no-fatal-infos`: exit 0, 0 warnings, 0 errors, 68 infos. PASSED.
- `flutter test`: 386 tests across 54 files, all passing. PASSED. Same count as the previous round — the only source changes since were the FFmpeg marker fix, the version bump and documentation, none of which add or remove tests.
- `node --test desktop/electron/url-validator.test.cjs`: 4 pass, 0 fail. PASSED.
- `kotlinc` over all 27 Kotlin sources with the Android 36 + Flutter classpath: compiles clean. PASSED.
- Android release build: BLOCKED. See `SAFI_FINAL_RELEASE_READINESS.md` for the exact prerequisites and the CI procedure.

## Phase 3 limitation review

1. Intermediate redirect hops (yt-dlp internal): still open, not fixable through the library API. Mitigation in place: resolved URL validated twice.
2. `getInfo` cannot be killed by id: bounded at 12 s instead. Unchanged, documented.
3. Best-effort process termination: unchanged, documented.
4. Diagnostics include the requested URL: still present. REQUIRES OWNER APPROVAL for redaction (design ready).
5. Stale signed playback URL: still present. REQUIRES OWNER APPROVAL for the retry design.
