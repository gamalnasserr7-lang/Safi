# SAFI — Final Engineering Audit

Repo: gamalnasserr7-lang/Safi · Upstream baseline 5107526560 (build 69) · Working tree: extracted copy of `android/` with accumulated uncommitted changes; local history d1c11b6 is not upstream · Date: 28 December 2026 · Nothing pushed, committed, zipped or released.

## 1. Verified architecture

- Flutter UI and state (`android/lib`, 52 files): one MethodChannel `safi`, one EventChannel `safi/events`, `dart:io` HTTP only, no HTTP package.
- Native (`android/android/app/src/main/kotlin/com/safi/safi_app`, 14 files): probe/search/download via youtubedl-android 0.18.1, MediaStore publication, crash log, update check, install gate.
- InnerTube client (`lib/services/innertube.dart`): search and player metadata without Python; engine is the fallback.
- Executors: `worker` 1, `searchWorker` 1, `probePool` 2, `downloadPool` 2, `captionPool` 2. All bounded; no cached-thread pools; no raw threads.
- Caches: Kotlin `infoCache` (30 min, cleared above 20 entries), InnerTube cache (10 min, 40 entries).
- Build: `minSdk 24`, `abiFilters arm64-v8a`, `useLegacyPackaging = true`, R8 off (the engine library resolves classes by name at runtime), release build signed by CI with the release keystore and verified by fingerprint; local release builds fall back to the debug key by design.

## 2. Findings by severity

Critical: none open. (C1 MediaStore data loss — fixed and verified in code; device confirmation outstanding.)

High, open:
- H5 GPLv3 distribution obligation. Evidence and options in `SAFI_LICENSE_AUDIT.md`. Release blocker, owner decision.
- H6 (fixed this round) FFmpeg re-extraction on every launch. `YtdlpPlugin.prepareFfmpeg` looked for `usr/bin/ffmpeg*` as its "already extracted" marker, but the shipped archive contains only `usr/lib` (verified by extracting `libffmpeg.zip.so` from the AAR). The marker never matched, so every app start deleted ~75 MB and re-extracted it. Fixed: marker is now `usr/lib/libavcodec.so*`, with the old `usr/bin` check kept as a fallback. Compile-verified; the effect is observable on a device as a faster cold start.

High, fixed earlier in the same tree: probe timeout now kills the engine process (H1), bounded `getInfo` (H2), formats merge no longer resets caption state (H3), raw thread per caption probe replaced by a bounded pool (H4).

Medium, open: stale signed playback URL on the direct-play path (M5, needs owner approval); redirect hops inside yt-dlp not validated per hop (M6, analysis in section 5).

Medium, fixed earlier: probe serialization (M1), IPv6/CGNAT gaps (M2), cancel-before-publish (M3), queue/engine cap mismatch (M4).

Low/informational: diagnostics include the requested URL (L1, needs approval); `getInfo` cannot be killed by id (L2); wholesale cache eviction above 20 entries (L3); 54 `catch (Throwable)` blocks sampled and each either falls back deliberately or records to the probe report (L4).

## 3. Security assessment

- URL validation: three mirrors with the same rules (scheme, control characters, leading dash, localhost, IPv4 private/loopback/link-local/CGNAT, IPv6 loopback/unspecified/ULA/link-local/site-local/documentation, IPv4-mapped in both textual shapes, blocked host list with subdomain matching, unparseable addresses rejected).
- Redirects: the initial URL is validated, the resolved `webpage_url` is validated at probe time and again at download start. Per-hop validation inside yt-dlp is not possible through the current API (see section 5).
- Filesystem: `safeDisplayName` strips separators and control characters and re-checks the canonical path before writing; temporary files are app-private.
- Updates: package name + signing certificate comparison against the installed app before install; CI re-signs and verifies the fingerprint.
- Privacy: no cookies, tokens or credentials are written; the failure report contains the requested URL (L1) and stays on the device unless exported.

## 4. Test evidence

analyze: 0 warnings, 0 errors, 68 infos. flutter test: 386 tests in 54 files, all passing. desktop validator: 4 pass / 0 fail. Kotlin: compiles clean over all 27 sources. Not run: Android release build (no SDK here), any device scenario, any live player-endpoint call, any benchmark. Details in `SAFI_TEST_REPORT.md` equivalents inside `SAFI_RELEASE_READINESS.md` and `SAFI_PERFORMANCE_RESULTS.md`.

## 5. Redirect safety (P4) — analysis

Stages: (1) initial URL validated in Dart and again in Kotlin before any engine call; (2) resolution happens inside yt-dlp; (3) the resolved `webpage_url` is validated at probe time (blocked list) and again at download start (blocked list + full URL rules); (4) media URLs extracted by the engine are not individually validated — they are signed YouTube CDN URLs and are not reachable through user input; (5) download-time URL is the same validated target.
Can per-hop validation be added? Not through this library: `YoutubeDL.execute` does not expose intermediate redirect targets, and the engine's HTTP stack is internal. Mitigations available without changing the engine: (a) validate the resolved URL before every download (done); (b) reject a resolved host that is a bare IP or a private range (the URL validator already does this on the resolved URL); (c) optional: a Dart-side HEAD request to the target before download to observe the final URL, at the cost of one extra round trip per download and a possible mismatch with what the engine actually fetches.
DNS rebinding: the engine resolves DNS itself; a rebinding attack against youtube.com is out of scope, but a user-supplied host that resolves to a private IP after validation would reach the engine. Closing that fully needs a resolver hook the library does not provide. This is stated, not hidden; it does not claim SSRF-proof behaviour.

## 6. Release blockers

1. Licensing decision (H5).
2. Device validation of every Kotlin change (none has run on hardware).
3. Owner approval for M5 (playback retry) and L1 (URL redaction) if they are wanted.


## 7. P3 design notes (no code changed)

### A. Stale signed playback URL

Root cause: the direct-play row uses `FormatOption.playUrl` produced by a probe that can be up to 30 minutes old (Kotlin `infoCacheTtlMs`). YouTube's signed stream URLs expire; when one is rejected, `player_screen.dart` `_open()` catches the error and shows «مش عارف أشغّل الفيديو ده مباشر. نزّله وشوفه من المكتبة.» with no recovery.

Proposed control flow (not implemented):
1. `_open()` fails → set a flag `triedFreshUrl = false` and call a new callback `onNeedFreshUrl` supplied by the app.
2. App side: if `triedFreshUrl` is false, call `_probe(url, playNow: true)` once with the probe cache bypassed for this call (a `force: true` argument on `InnerTube.player` and on the Kotlin `cached()` lookup).
3. On success, replace the route with a fresh `PlayerScreen` using the new `playUrl` and `triedFreshUrl = true`.
4. On failure, show the existing message unchanged. No third attempt, no retry loop.

Regressions to watch: an extra preparing state on slow networks; a second probe could race with a sheet that is already open (the existing `_inflightProbes` dedupe covers it); cache-bypass must not write a partial result back.

Tests that would be added: unit test that a rejected URL triggers exactly one re-probe; widget test that a second failure shows the existing message; test that a successful refresh plays without a sheet opening.

Files that would change: `lib/screens/player_screen.dart`, `lib/app.dart`, `lib/services/innertube.dart` (force flag), `YtdlpPlugin.kt` (`cached(force)`).

### B. URL redaction in diagnostics

What is written today: `note("request: url=$target mode=… formatId=… height=… …")` in the download job, and `lastProbeReport` lines that can include the resolved URL. The file stays in app storage and is only shared when the user exports it.

What must be redacted: query strings on the requested and resolved URLs (they can carry tracking parameters and, for some sites, tokens), any `Cookie`/`Authorization`-style header values (none are logged today, verified by reading the logging calls), and any per-device identifier beyond what is already needed for support.

What must stay: host, path shape (video id is fine to keep for support), mode, formatId, height, sizes, timings, stage names, exception classes and messages.

Example (fabricated):
before: `request: url=https://www.youtube.com/watch?v=abc123&list=RDabc&si=SECRET&pp=xyz mode=video formatId=137`
after: `request: url=https://www.youtube.com/watch?v=abc123 mode=video formatId=137 (query redacted: 3 params)`

Implementation shape: one helper `redactUrl(String)` in Kotlin used by every `note(...)` that prints a URL, keeping scheme+host+path and replacing the query with `(query redacted: N params)`.

Files that would change: `YtdlpPlugin.kt` (helper + call sites), `lib/services/crash_log.dart` if it formats URLs. Tests: unit test for `redactUrl` with edge cases (no query, empty query, userinfo, fragment).
