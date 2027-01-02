# SAFI — Change Log (this round)

Baseline: upstream 5107526560 + uncommitted working set. Nothing pushed.

## Kotlin (`android/android/app/src/main/kotlin/com/safi/safi_app/`)

- `YtdlpPlugin.kt`
  - namespaced ids: `dl_<uuid>` for downloads, `probe_<uuid>` for probes. Why: a probe cancellation must never reach a download. Finding H1.
  - `startProbe()` kills the previous probe id; probes run on `probePool`. Why: latest-wins, no queueing behind a slow extraction. Findings H1, M1.
  - `attemptWithDeadline` passes its id into `dumpJson`/`execute` and calls `destroyProcessById(id)` on timeout. Why: `Future.cancel` does not stop the process. Finding H1.
  - `libraryInfoWithDeadline` bounds the deprecated `getInfo` fallback at 12 s. Finding H2.
  - `fetchCaptionsInBackground` now schedules on `captionPool` with `captionJobs` dedupe; body extracted to `fetchCaptions`. Finding H4.
  - pre-publication `stoppedJobs` check. Finding M3.
  - `MAX_PARALLEL_DOWNLOADS = 2`. Finding M4.
  - ffmpeg subtitle mux (`muxSubtitleInto`) with sidecar fallback, `embedSubtitle` argument. Feature work, user-approved.
  - blocked-host and URL re-check of the resolved `webpage_url` at download start. Finding M2.
- `MediaStoreSaver.kt`
  - `copyInto` verifies stream, exceptions and size; incomplete rows deleted; source kept on failure; `publishText(videoStem)` names the sidecar after the real video file. Finding C1.
- `UrlValidator.kt`
  - `isLocalOrPrivateV6`, `expandV6`, CGNAT range, unparseable addresses rejected. Finding M2.

## Flutter (`android/lib`)

- `models/models.dart`: `mergeFormatsEvent` preserves `captionsChecked` (H3); `DownloadItem` carries `videoId`, `embedSubtitle`, `subtitleEmbedded`; settings clamp concurrency to 2 (M4).
- `services/queue_manager.dart`: `maxLimit = 2` (M4).
- `services/url_validator.dart`: IPv6 + CGNAT parity (M2).
- `services/innertube.dart`: ANDROID → ANDROID_VR player clients, visitorData, `lockupViewModel` parsing, persistent HTTP client, 5 s timeout, `params` video filter.
- `services/subtitles.dart`: `translatable`/`translateTo`/`urlFor`/`translatedTo`/`withArabicTranslations`, entity + tag cleaning, `normalizeCues`, `cuesToSrt`.
- `services/ytdlp_service.dart`: `embedSubtitle`, `publishSubtitle(videoName:)`.
- `widgets/format_sheet.dart`: instant languages when known + background refinement (approved), embed/sidecar chips (approved), translated-language rows (approved), skeleton limited to the quality rows.
- `screens/settings_screen.dart`: concurrency 1–2 (M4).
- `app.dart`: canonical-id probe key, additive fast-path tracks, stale-probe error guard, `.srt` sidecar with the real stem, one re-resolve on 403/410/empty, visitor header on timedtext, embed flag plumbed through.

## Desktop

- `desktop/electron/url-validator.cjs`: IPv6 ranges + `expandV6` (M2).

## Tests

- New: `test/subtitle_clean_test.dart`, IPv6 cases in `test/url_validator_test.dart`, caption-state case in `test/subtitle_payload_test.dart`, four InnerTube cases.
- Updated: `test/queue_manager_test.dart`, `test/download_phase_test.dart`, `test/subtitle_choice_test.dart` for the 2-download cap and the `.srt` name.
- Signature updates only: `test/watch_prepare_test.dart`, `test/watch_row_test.dart`, `test/sheet_rows_test.dart`, `test/subtitle_cases_test.dart`, `test/media_card_play_test.dart`, `test/youtube_tap_test.dart`, `test/browser_chrome_test.dart`, `test/clipboard_row_test.dart`, `test/search_states_test.dart`.

Full diff: `safi-changes-2026-12-28.patch` (89 files, 10,665 insertions, 561 deletions against the local baseline d1c11b6; includes work from earlier batches in the same working set).
