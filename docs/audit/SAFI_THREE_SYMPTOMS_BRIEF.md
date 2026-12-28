# Safi: three symptoms on a real device — technical brief for external review

This is a working brief, not a release note. It describes one Android application, three user-visible
symptoms, the code paths that produce them, what has already changed, and what is still unknown. Code
excerpts are short and exact, each with its file and symbol. Nothing here is a benchmark; the measured facts
are listed separately from the hypotheses.

## 1. Environment

- Application: Safi, a Flutter Android app whose purpose is downloading and playing video. Package
  `com.safi.safi_app`. Version `1.0.0`, versionCode 76 in the build under discussion (CI uses the workflow run
  number as versionCode). The app has no analytics and no ads.
- Device: OnePlus CPH2465, Android 15 (SDK 35), ABI arm64-v8a. Free space reported by the app: 1,285,124,096
  bytes.
- Download engine: `youtubedl-android:library:0.18.1` with yt-dlp `2026.12.12` and the matching
  `youtubedl-android:ffmpeg:0.18.1` package, driven from Kotlin (`YtdlpPlugin.kt`) over a method channel.
  The ffmpeg executable is the APK's `libffmpeg.so` (an ELF PIE binary) in the native library directory;
  the ffmpeg package unpacks only `usr/lib` (184 shared libraries), never `usr/bin`.
- Metadata fast path: a hand-written InnerTube client (`lib/services/innertube.dart`) calling
  `https://www.youtube.com/youtubei/v1/player`. Two pinned clients are tried in order: `ANDROID 19.44.38`,
  then `ANDROID_VR 1.60.19`, each with a 5 s timeout. It returns title, channel, duration, thumbnail and
  `captionTracks`. It does not return formats; formats come only from yt-dlp.
- Probe budgets (Kotlin, `YtdlpPlugin.kt`): client chain `"android_vr,web,tv"`, total budget 28 s
  (`probeTotalBudgetMs`), default-client retry 8 s (`probeFallbackBudgetMs`), library fallback 12 s,
  non-YouTube extraction 40 s, `--socket-timeout 20`.
- Caption path: InnerTube `captionTracks` → `usableSubtitleTracks()` → the quality sheet → the player fetches
  the track URL with `X-Goog-Visitor-Id` and `fmt=json3` → `parseCues()`. Separately, yt-dlp may return
  caption tracks with the extraction (`tracksFromWinner`), and a download-time sidecar path exists. There is
  no third-party transcript service in the discovery path.

## 2. Symptom A — playing a search result does not start playback

What the user sees: he taps a search result; the app shows «بنجهّز الفيديو…» ("preparing the video") and the
player does not open immediately, unlike YouTube.

Code path: `lib/app.dart`, `_playResult` → `_probe(result.url, playNow: true)`.

```dart
Future<void> _playResult(SearchResult result) async {
  if (_preparingWatch) return;
  _setUrl(result.url);
  final media = await _probe(result.url, playNow: true);
  if (media == null || !mounted) return;
  await _playMedia();
}
```

`_probeOnce` shows the prepare overlay *before* the engine answers, when `playNow` is set:

```dart
} else if (playNow) {
  _showPrepareOverlay(handOver: false);
}
```

That overlay is the «بنجهّز الفيديو…» dialog (`watchPrepareLabel`), so during a probe of up to 28 s the user is
told a video is being prepared while in fact only metadata is being fetched. When the probe returns, playback
starts from the direct stream if any format carries both audio and a URL (`streamSourceFor`); otherwise the
app falls back to the old download-and-merge path (`prepareForWatch`).

Changed already, in build 76: the probe runs InnerTube and yt-dlp concurrently (`ProbeSession`), so the
formats arrive as soon as the engine answers rather than after metadata. Unchanged: the overlay is still
shown during the probe.

Unexplained: whether his videos have a streamable format at all, i.e. whether `streamSourceFor` returns null
and the app genuinely falls back to a download. That distinction is visible in the trace
(`RESOLVE_END success=0` followed by `FALLBACK_BEGIN reason=no_stream_url`).

## 3. Symptom B — the quality sheet ends with «يوتيوب مش بيرد على الطلب»

What the user sees: the YouTube sheet stays on skeleton rows and then reads «يوتيوب مش بيرد على الطلب.
الاتصال بطيء أو محجوب، جرّب شبكة تانية.» ("YouTube is not answering the request. The connection is slow or
blocked, try another network.").

Code path: the sentence is `tooSlowMessage` (`lib/services/engine_errors.dart`) chosen by `humanEngineError`
when the engine's error text contains "timed out"/"timeout"; it is also the text of the sheet's 45 s
skeleton timer (`format_sheet.dart`). A network that is genuinely absent produces «مفيش نت» instead, from a
different branch that matches socket/DNS text first.

What the engine does for a YouTube link (`YtdlpPlugin.kt`, `resolveFast`):

```kotlin
private val clientChain = "android_vr,web,tv"
private val probeFirstBudgetMs = 9_000L
private val probeFallbackBudgetMs = 8_000L
private val probeTotalBudgetMs = 28_000L
...
val first = attemptWithDeadline(target, clientChain, probeTotalBudgetMs)
```

and each attempt runs yt-dlp as a player extraction:

```kotlin
request.addOption("--skip-download")
request.addOption("--dump-json")
request.addOption("--socket-timeout", "20")
if (client.isNotEmpty()) {
    request.addOption("--extractor-args", "youtube:player_client=$client")
}
```

Contrast with search, which succeeds on the same device and connection:

```kotlin
val request = YoutubeDLRequest("ytsearch$limit:$query")
request.addOption("--flat-playlist")
request.addOption("--dump-single-json")
request.addOption("--no-warnings")
```

Search is a lightweight query against YouTube's search endpoint; the probe asks for playable formats, which
YouTube gates behind its bot check for many mobile-carrier and datacenter addresses.

Changed already, in build 76: the concurrency change (metadata no longer delays the engine) and the sentence
itself, which used to read «خد وقت أطول من المعتاد. جرّب تاني بعد شوية.» and told him to wait.

Unexplained: whether the request was refused or merely slow. The engine's own `last error` line distinguishes
them ("Sign in to confirm you're not a bot" / "LOGIN_REQUIRED" versus "Read timed out"), and no report from
build 76 has been captured yet.

## 4. Symptom C — subtitles never appear

What the user sees: in the sheet, for a YouTube video, «مفيش ترجمة في الفيديو ده.» ("This video has no
subtitles"). In the player, either nothing, or (before build 76) nothing at all with no message.

Code path, in order:
1. InnerTube `parsePlayer` builds `captionTracks` from the player response and keeps only entries with a
   `languageCode` and a `baseUrl`; `usableSubtitleTracks()` deduplicates by base language.
2. The sheet renders whatever the current `MediaInfo.subtitles` holds and, when the user turns the toggle on
   with no known tracks, waits up to 25 s for the engine's caption answer (`captionsTimer` in
   `format_sheet.dart`).
3. The player fetches the chosen track's `baseUrl` directly (`_pickTrack` in `player_screen.dart`), now with
   `X-Goog-Visitor-Id` and `fmt=json3`, then `parseCues()` (JSON3 or WebVTT).
4. If the engine reports captions, they arrive as `subtitles` in the probe payload (`tracksFromWinner`).

The sentence he saw is produced by `subtitleNoneText` (previously inline in `format_sheet.dart`):

```dart
String subtitleNoneText({required String source, required bool captionsChecked,
    required bool timedOut, required bool problem}) {
  final isYouTube = source.toLowerCase().contains('youtube');
  if (!isYouTube) return 'مفيش ترجمة متاحة للفيديو ده.';
  if (captionsChecked) return 'مفيش ترجمة في الفيديو ده.';
  if (timedOut || problem) return 'ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.';
  return 'مفيش ترجمة في الفيديو ده.';
}
```

So «مفيش ترجمة في الفيديو ده.» for a YouTube video means `captionsChecked == true`: the engine answered, and
the payload either carried no usable tracks or carried an empty `subtitles`/`automatic_captions` key, which
the Kotlin side treats as a confirmed "none".

Changed already, in build 76: the player fetch sends the visitor identity and requests `fmt=json3`, and both
success and failure now write `SUBTITLE_TRACK_FETCH_BEGIN/END` with `status`, `bytes` and `cues`.

Unexplained: whether InnerTube returned any `captionTracks` for his video, and whether the engine's caption
answer was a real "none" or a client that does not expose captions. Both are in the trace
(`SUBTITLE_INNERTUBE_END tracks=`, `SUBTITLE_ENGINE_END tracks= checked=`) and neither has been seen yet.

## 4b. Requirement — subtitles must work for Facebook too, not only YouTube

This is a product requirement from the owner, not a suggestion. Current state, stated exactly:

- Discovery is YouTube-only. InnerTube is called only when `youtubeVideoId(url) != null`; for a Facebook link
  that is null, so no InnerTube call happens.
- The engine can return captions for any source. `YtdlpPlugin.kt` reads `subtitles` and
  `automatic_captions` from the yt-dlp JSON (`tracksFromWinner`), and yt-dlp's Facebook extractor does populate
  them. From the installed yt-dlp 2026.10.21, `yt_dlp/extractor/facebook.py` contains, for example:

```python
automatic_captions, subtitles = {}, {}
for caption in traverse_obj(video, (... 'video_available_captions_locales', ...)):
    ...
    'url': caption['captions_url'],
...
captions_url = traverse_obj(video, ('captions_url', {url_or_none}))
if captions_url and not automatic_captions and not subtitles:
    (automatic_captions if is_broadcast else subtitles)[locale] = [{'url': captions_url}]
...
subtitles_src = f[0].get('subtitles_src')
if subtitles_src:
    subtitles.setdefault('en', []).append({'url': subtitles_src})
```

  So the plumbing for non-YouTube captions already exists on both sides: the extractor can emit tracks, and the
  app reads them. What does not exist is a caption *discovery* step for non-YouTube sources beyond that.
- Measured in this sandbox, one public Facebook video (the one yt-dlp's own test suite uses,
  `https://www.facebook.com/watch/?v=10153231379946729`), with local yt-dlp 2026.10.21:

```
[facebook] 10153231379946729: Downloading webpage
10153231379946729 has no automatic captions
10153231379946729 has no subtitles
```

  That is a real answer from the extractor, not an error: the extractor ran, the video is reachable, and it
  reports no caption tracks for that video. It proves the path returns a definite answer for Facebook; it does
  not prove that a Facebook video which *has* captions would produce tracks our app can use.
- Unmeasured: no Facebook video with captions was available to test, so neither the shape of `captions_url`
  (WebVTT vs something else) nor whether it needs cookies was verified. Facebook caption URLs are served from
  CDN hosts and are usually WebVTT, which `parseCues` handles, but that is an expectation, not a measurement.
- Sentence behaviour: since the engine's answer for a non-YouTube source is a real answer, the sheet now says
  «مفيش ترجمة متاحة للفيديو ده.» ("no subtitles are available for this video") instead of the retry sentence,
  and the payload marks `captionsChecked` true for non-YouTube sources so the sheet does not wait 25 s for a
  discovery step that does not exist. That change is in the working tree, not yet in a published build.

Open questions for the reviewer, added to the list in section 7 as 11-13.

## 5. Evidence actually collected

From the admin report (build 72, before the current fixes):
- `yt-dlp: 2026.12.12`, `ffmpeg binary: false`, `ffmpeg dir: true`, `ffmpeg usr/bin: missing`, `ffmpeg usr/lib`
  fully populated. The `false` was a bug in our own check (it looked for a binary in `usr/bin`, which this
  package never contains); fixed since.
- `last stage:` empty, `probe timings: (no probe yet)`, `last error:` empty — a probe had not run in that
  process. The only recorded download attempt was from the previous day, `stage=download`,
  `selector=b[ext=mp4]/b`, `ERROR: [download] Got error: [Errno 32] Broken pipe. Giving up after 10 retries`.
- Free space 1.2 GB, so space is not the constraint.

From screenshots and voice notes on build 76:
- Search returns 91 results quickly on the same connection.
- A Facebook link populates the sheet with 1920p and 1280p and the row «شاهد دلوقتي (أسرع جودة)».
- A YouTube link shows the new timeout sentence.
- A YouTube sheet stays on «بنجهّز الفيديو…» with four skeleton rows, and its subtitle line reads «مفيش ترجمة
  في الفيديو ده.».

Not measured, and this matters: no `probe plan:` line, no per-client timings, no `SUBTITLE_TRACK_FETCH_END`
values, no `RESOLVE_END` result from a play tap on build 76. Every performance claim in this document is
therefore qualitative.

## 6. Leading hypothesis, with alternatives

H1 (leading): YouTube refuses the player-extraction request from his carrier address, while the search
endpoint is not gated the same way. Predicts: `last error` contains "Sign in to confirm you're not a bot" or
"LOGIN_REQUIRED"; `probe timings` shows each client failing quickly rather than at the budget boundary.
Alternative H1b: the extraction is not refused but slow (cold python start plus three clients), and the 28 s
budget is simply exhausted. Predicts: `probe timings` shows attempts ending at the budget, and `last error`
saying "timed out".

H2: the videos he tries have no progressive format with both audio and a URL, so playback always falls back to
download-and-merge, which then fails for an unrelated reason. Predicts: `RESOLVE_END success=0` and
`FALLBACK_BEGIN reason=no_stream_url` on a play tap.

H3: for subtitles, InnerTube returns caption tracks but the engine reports none (or the reverse), and the
sheet's `captionsChecked` reflects only the engine. Predicts: `SUBTITLE_INNERTUBE_END tracks` > 0 together
with `SUBTITLE_ENGINE_END checked=1 tracks=0`. If both are zero, the video genuinely has no captions reachable
by either path.

H4 (suspected, not yet supported by any measurement): the device's network path resets long-lived HTTPS
streams, which would explain both the probe timeouts and the earlier `Broken pipe` in a download. Predicts:
failures cluster on large responses and long-lived connections, and succeed on short ones like search.

## 7. Questions for the reviewer

1. Given yt-dlp 2026.12.12 and youtubedl-android 0.18.1, which `youtube:player_client` values currently
   return playable formats from a residential/mobile address without cookies or a po_token, and in what order
   should a three-client chain try them?
2. Is `--extractor-args youtube:player_client=android_vr,web,tv` a sound chain, or does including `web` first
   provoke the bot check and poison the retries?
3. Would `--extractor-args youtube:player_skip=webpage,configs` or `--no-check-certificates`-style options
   reduce the number of gated requests, and what do they cost in completeness?
4. Is a 28 s total budget with an 8 s default retry the right shape for a cold python start on a mid-range
   Android device, or should the first attempt be longer and the fallbacks shorter?
5. For captions: does the `ANDROID` InnerTube client still return `captionTracks` for ordinary videos, or has
   that moved behind a po_token? If the latter, is the `ANDROID_VR` or `WEB` client the better source?
6. When a YouTube player response carries `captions.playerCaptionsTracklistRenderer.captionTracks` with
   `baseUrl`, does appending `fmt=json3` remain valid in 2026, or must the `fmt` be left untouched?
7. Is `X-Goog-Visitor-Id` alone sufficient to fetch a `baseUrl` from a fresh app process, or is a matching
   `visitorData` inside the player request context also required?
8. For the «preparing» overlay: is showing it during metadata resolution defensible, or should the player open
   immediately with a buffering state and resolve in the background?
9. Which single experiment would separate H1 from H1b fastest on a device we cannot attach a debugger to?
10. Is there a structural reason a Flutter `video_player` surface would fail to show captions that are parsed
    correctly, that we should check before blaming the fetch?
11. For a Facebook video that has captions, what does yt-dlp 2026.12.12 actually return in `subtitles` /
    `automatic_captions`: which URL shape, which container, and does fetching it require cookies or a session?
12. Is `--write-subs --sub-langs <lang> --convert-subs srt` sufficient for a Facebook caption URL, or does the
    sidecar path need a different fetch because the URL is CDN-signed and short-lived?
13. Is there a reliable way, without a browser session, to enumerate Facebook caption languages for a public
    video through this engine — or is the only honest behaviour to read whatever the extractor returns and say
    "not available" when it returns nothing?

## 8. Constraints the code must keep

- No refactor of the download pipeline; download semantics stay as they are.
- No change to the subtitle source hierarchy (engine, then InnerTube, then the download-time sidecar).
- The test suite only grows; it currently has 492 passing tests and zero warnings in `flutter analyze`.
- Subtitle source priority stays as it is: engine first, then InnerTube, then the download-time sidecar.
- Every user-facing sentence stays plain Arabic; technical identifiers stay in the diagnostics report.
- Nothing is claimed as verified on a device unless it was run on a device.

## 9. What is needed from the device

One admin report, copied from the dev screen after: (a) one search that returns results, (b) one tap on a
search result that reaches the timeout sentence, (c) one paste of the same YouTube link, (d) one attempt to
turn subtitles on for that video. The report must contain the `probe plan:`/`probe timings` line, the
`last error` line, and the `SAFI_DISCOVERY` block with `QUALITY_*` and `SUBTITLE_*` events. With those four
lines, H1/H1b, H2 and H3 are each decidable.
