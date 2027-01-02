# SAFI — full engineering audit

Scope: the working tree used for build 72/73. Source of truth for every finding is a file and symbol in
this tree; nothing here is inferred from a description.

- Audited tree: repo-relative `android/` (Flutter), `android/android/` (Kotlin host), `.github/workflows/`,
  `scripts/`, `docs/audit/`.
- Audited GitHub `main`: `c57dc380869a4b71ed33ac9a26fa91095a90e084` ("build 71").
- Discrepancy, resolved: the audited GitHub snapshot does not contain `android/lib/services/play_trace.dart`,
  `streamSourceFor`, or the reconnect implementation, because none of that work is pushed. Those exist only in
  this working tree. All findings below refer to this tree.

Severity: P0 release-blocking, P1 high, P2 meaningful, P3 low. Status: confirmed / suspected / unverified.

---

## F-01 — P1 — a UI-only APK could be uploaded and, in principle, published

File: `.github/workflows/build.yml`, `.github/workflows/publish.yml`.

Behaviour before the fix: when the full engine build failed, the workflow rebuilt without yt-dlp/ffmpeg
(`Fall back to a UI-only APK`) and **uploaded the artifact before** the refusal step
(`Refuse to publish a build without the engine` sat after `Upload APK artifact`). `publish.yml` selected
whatever `*.apk` arrived with `find incoming -name '*.apk' | head -1` and had no build-mode check. The run
did fail at the end, so `publish` (which requires `conclusion == success`) did not run — but a UI-only APK
still existed as a downloadable artifact of a failed run, and nothing in `publish.yml` itself proved the
artifact was a full build.

Why it matters: a phone without the engine installs and looks normal, then every download reports "engine
missing". That is the worst possible artifact to hand to a user.

Reproduction: force `flutter build apk` to fail (e.g. break a Kotlin import) and let the fallback run.

Fix applied:
- The refusal step now runs **before** the upload (build.yml:176), so no UI-only artifact is produced at all.
- `apk-mode.txt` (`full` / `ui-only`) is written next to the APK and uploaded with it.
- `publish.yml` checks out the built commit and runs `scripts/verify-release-artifacts.sh`, which fails on any
  `*ui-only*` path, on a missing marker, on a marker that is not `full`, and on anything other than exactly one APK.
- Regression tests: `android/test/release_guard_test.dart` (6 cases, including the failure paths).

Status: confirmed, fixed, tested. Not yet exercised in a real CI run.

## F-02 — P1 — diagnostics exported unredacted URLs and command arguments

File: `android/android/app/src/main/kotlin/com/safi/safi_app/YtdlpPlugin.kt`.

Behaviour before the fix: the download diagnostic wrote `request: url=$target ...`, the full yt-dlp command
(`args (ours)` and `args (full, with the library's own)`), every `engine>` line, and up to 200 000 characters
of stdout and stderr, into a report that the user exports to `Downloads` or shares as text. Signed URLs
(`expire`, `sig`, `token`), tracking parameters and any cookie header in those strings travelled with it.

Why it matters: the report leaves the device by design. A signed media URL is a bearer credential while it
lives, and tracking parameters identify the user.

Fix applied:
- New `Redact.kt`: keeps scheme, host, path and the `v` / `itag` values, drops every other query parameter,
  strips `user:pass@`, and replaces the value of cookie/authorization/bearer/api-key headers with `<redacted>`.
- Applied to the request line, both argument lines, every engine line, stdout and stderr.
- Dart side: `android/lib/services/redact.dart`, applied to the whole admin report text before it is copied,
  shared or exported (`admin_screen.dart`, `_reportText`).
- Evidence: a compiled Kotlin harness printed `https://rr3---sn-abc.googlevideo.com/videoplayback?v=abc123DEF45&itag=22`
  from a URL that carried `expire`, `sig`, `token` and `user`; the cookie line printed `Cookie: <redacted>`.
- Regression tests: `android/test/redact_test.dart` (6 cases).

Status: confirmed, fixed, tested at unit level and by the Kotlin harness. Not verified against a real report on a device.

## F-03 — P1 — a timed-out library call could occupy one of two probe threads permanently

File: `YtdlpPlugin.kt`, `libraryInfoWithDeadline` (line 1087), `probePool` (line 107).

Behaviour: `probePool` has 2 threads. The fallback path calls the library's `getInfo` inside that pool with a
12 s budget and, on timeout, calls `future.cancel(true)` only. `cancel(true)` interrupts the waiting thread;
it does not stop the python process, and the library's `getInfo` accepts no process id, so
`destroyProcessById` cannot reach it. A call that ignores the interrupt keeps its pool thread. Two such
timeouts leave the probe pool with no threads, and every later probe queues behind them — the quality sheet
then stays on skeletons until the app is restarted. That is one plausible mechanism for the build-71 symptom.

Contrast: the main path (`attemptWithDeadline`, line 1273) registers an id and calls
`YoutubeDL.getInstance().destroyProcessById(id)` after `cancel(true)`, which is the correct pattern.

Fix applied: the library fallback now has its own single-thread executor (`libraryPool`, line 113) and a
`libraryBusy` guard, so a stuck call cannot consume either probe thread and a second fallback attempt is
refused with a logged note instead of queueing behind it.

Residual limitation, stated plainly: the python process behind a timed-out `getInfo` is still not killed,
because the library API exposes no handle for it. Fixing that fully means replacing that call with an
`execute(request, id)` path, which changes the fallback's parsing and needs its own verification.

Status: confirmed from source, mitigated and compiled. Not reproduced on a device.

## F-04 — P2 — `HttpClient` leaked on the subtitle-track failure path

File: `android/lib/screens/player_screen.dart`, `_pickTrack`.

Before: `final client = HttpClient();` … `client.close();` only on the success path; any exception left the
client (and its sockets) open. Fix: the client is closed in a `finally` block (`client.close(force: true)`).
Same pattern verified elsewhere: `app.dart` `_fetchSubtitleCues` and `transcript_api.dart` `_httpFetch` already
close in `finally`; `update_service.dart` closes in `finally` as well.

Status: confirmed, fixed.

## F-05 — P2 — player controls went stale while subtitles did not change

File: `player_screen.dart`, `_startCueTicker`.

Before: the 250 ms timer called `setState` only when the cue text changed, and `_onPlayerValue` rebuilt only on
buffering or error transitions. In a video with no subtitle track, the progress bar and the play/pause icon
never moved. Fix: the timer rebuilds every 250 ms; cue text is still only recomputed, not animated.

Status: confirmed, fixed. No widget test: the screen needs a real `VideoPlayerController`, and this tree has
no fake `VideoPlayerPlatform`. The behaviour change is a rebuild frequency, not a state machine.

## F-06 — P2 — quality discovery is serialized behind InnerTube metadata

File: `android/lib/app.dart`, `_probeOnce` (lines 1537 and 1579).

`final fast = await _innerTube.player(videoId);` completes before `final probed = await _service.probe(url);`
starts. `InnerTube.player` tries `ANDROID` then `ANDROID_VR`, each with a 5 s timeout (`innertube.dart`,
`timeout` default). Formats, however, come only from the engine probe. So the engine — the thing the user is
waiting for — cannot start until metadata resolves, worst case about 10 s later.

Smallest justified fix (not applied; needs measurement first): start both futures and await them together,
publishing the fast metadata as soon as it arrives, keeping the merge order (`mergeSubtitleSources`) unchanged.
Instrumentation already in the tree: `QUALITY_REQUEST_BEGIN`, `QUALITY_METADATA_READY`,
`QUALITY_INNERTUBE_BEGIN/END` per client, `QUALITY_FORMATS_READY`, `QUALITY_UI_RENDERED`, `QUALITY_REQUEST_END`.

Status: confirmed from source; impact unmeasured on a device.

## F-07 — P2 — the same video can be probed twice

File: `app.dart`, `_probe` — the in-flight key is `'$canonical|$openSheet|$playNow|${provisional?.id}'`.

Tapping play and then opening the quality sheet for the same video produces two different keys, so two engine
probes run. The trace logs `cache=inflight` only within one key, which is what will quantify it.

Status: confirmed from source; frequency unmeasured.

## F-08 — P2 — subtitle "checking" state can hold for 25 s

File: `android/lib/widgets/format_sheet.dart` (line 244) — `captionsTimer = Timer(const Duration(seconds: 25))`.

It is cancelled the moment usable tracks arrive or the engine reports `captionsChecked`, and it only drives the
"searching for a subtitle" row; formats are unaffected. Whether 25 s is too long is a product judgement, and the
subtitle trace (`SUBTITLE_*`) exists to measure it.

Reviewer claim checked: "the external Transcript API is queried first, with an 8 s timeout, before subtitles
show". Not true in this tree. `TranscriptApi` is constructed in `app.dart` (line 80) and called only at
`app.dart:491` (`_transcriptApi.vtt(...)`), which is the download-time sidecar fallback. `format_sheet.dart`
receives a `transcriptApi` parameter (line 47) and never calls it. Subtitle discovery is InnerTube + engine only.

Status: confirmed (timer), claim refuted (external API in discovery).

## F-09 — P3 — there is no true first-frame measurement

`video_player_android` 2.13.0's `ExoPlayerEventListener` implements `onPlaybackStateChanged`,
`onTimelineChanged`, `onPlayerError`, `onIsPlayingChanged`, `onTracksChanged` and the track callbacks; it does
not expose `onRenderedFirstFrame`, and `VideoEventType` has no first-frame member. The event is therefore
`FIRST_POSITION_TICK`, and the derived metric is `tap_to_first_position_tick_ms`; `tap_to_first_frame_rendered_ms`
is printed as `-`. Getting a real number means forking the plugin or replacing the player.

Status: confirmed, documented in code and in the report.

## F-10 — P3 — build outputs are committed in the repository

`android/META-INF/main.kotlin_module`, `desktop/build/icon-256.png`, `icon-32.png`, `icon.ico`, `icon.png` are
tracked at `c57dc38`. They are not source. Removing them is a repository-hygiene change, not a code fix.

Status: confirmed.

## F-11 — P2 — the working tree is missing a file that exists in the repository

`android/lib/services/youtube_chrome_hide.dart` is tracked at `c57dc38` and absent from this working tree.
Nothing in this tree references it (no import), and the suite passes without it, so it is dead code here — but
the overlay must not delete it, and nobody has decided whether it should stay. Owner/main decision.

Status: confirmed (file lists compared with `git ls-tree`).

## F-12 — P1 (packaging) — the delivered archive did not match the repository layout

The first two archives put the Flutter project at the archive root (`lib/`, `pubspec.yaml`), while the
repository keeps it under `android/`. Overlaying such an archive on the repo would leave the real project
untouched and scatter files at the root. Corrected: the archive now mirrors the repository (`android/…`,
`.github/…`, `docs/…`, `scripts/…`, root files).

Status: confirmed, corrected.

## F-13 — P1 — the build-71 device defect is still undiagnosed

On the user's phone, build 71 opens the quality sheet with the title from the fast path and never receives
format rows; search also times out. The probe/formats code is identical between builds 70 and 71, so this is
the engine failing on that device, not a regression introduced by 71. F-03 is a plausible mechanism; the
traces now in the tree are how it will be proven. No device was available for this audit.

Status: confirmed symptom, root cause unverified.

## F-14 — P3 — analyzer noise

`flutter analyze --no-fatal-infos`: 0 warnings, 0 errors, 76 info-level lints. CI fails on warnings, so this is
not a gate; it is noise that hides a real warning when one appears.

## F-15 — P2 — distribution licensing is not finished

`LICENSE` at the repo root is GPLv3; `docs/audit/SAFI_LICENSE_AUDIT.md` and `SAFI_LICENSE_STATUS.md` record
GPLv3 obligations from `youtubedl-android` and the FFmpeg build, plus missing third-party notices and the absent
in-app licence screen. This audit did not re-derive the dependency licences from the artifacts, and no licensing
decision is made here. It is the owner's decision.

Status: unverified in this pass (documentation exists; artifacts not re-inspected).

## F-16 — P3 — SSRF coverage is partial by construction

`UrlValidator.kt` rejects non-http(s) schemes, control characters, blocked hosts and local/private IPv4 and IPv6
literals at entry. Redirect hops happen inside yt-dlp, where this code cannot inspect them. Stated as a
limitation, not as protection.

---

## Areas inspected and found without a defect worth reporting

- Playback route: a stream with audio and a URL is the only thing played directly (`streamSourceFor`), and the
  download path is unreachable when a stream exists — proven by `android/test/playback_route_test.dart`
  (onStream fires once, onPrepare zero times).
- Reconnect lifecycle: single-flight, generation-based staleness, ownership table, state restore
  (`android/lib/services/reconnect.dart`, 10 tests in `android/test/reconnect_test.dart`).
- Cancellation of a running download/engine job: `destroyProcessById` is used on the probe path and on download
  cancellation (`YtdlpPlugin.kt`), so a cancelled job does not keep consuming the pool.
- Update path: signing certificate is verified in CI against the keystore's own fingerprint, and the APK is
  re-signed with the release key; the app verifies the downloaded APK before install (`InstallGate.kt`).

## Hypotheses that need evidence before any change

1. That the 25 s caption window is user-visible in practice (F-08). Needs the subtitle trace from a device.
2. That InnerTube serialization (F-06) is a large share of the wait. Needs `QUALITY_METADATA_READY` vs
   `QUALITY_FORMATS_READY` deltas.
3. That the build-71 failure is the probe pool starving (F-03). Needs the `probe timings` line and the stage
   from his report.
