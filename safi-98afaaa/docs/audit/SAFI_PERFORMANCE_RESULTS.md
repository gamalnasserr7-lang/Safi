# SAFI — Performance Results

No benchmark results exist. Nothing in this document is a measurement except the single item marked as such.

## What was measured

- InnerTube `/youtubei/v1/search` from the audit sandbox: approximately 700 ms for a first page of 12 results, single sample. This is a server-side sandbox network, not a phone and not the user's connection. It proves the endpoint answers; it is not a product benchmark and must not be quoted as one.

## What was not measured, and why

- Stage A card latency, Stage B formats latency, subtitle discovery, subtitle download, download start, cancellation latency, cold start, memory and CPU: require a device or emulator. None is available in this environment.
- Live player endpoint behaviour: `youtubei/v1/player` returns LOGIN_REQUIRED to every client from this network, so the fast path has never completed here.
- Before/after comparison for this round: the only performance-relevant change is the FFmpeg re-extraction fix, and its effect (several seconds of cold start removed) can only be timed on hardware.

## Measurement template (to run on a device)

For each metric: same device, same network, same video set, at least 5 runs, report median and p95, separate cold and warm cache.

Metrics and how to capture them:
1. Cold start: `adb shell am start -W -n com.safi.safi_app/.MainActivity` → `TotalTime`.
2. First-page search: timestamp at submit, timestamp at first rendered row (log both in the app's diagnostics).
3. Stage A card latency: probe start to card visible (the draft `MediaInfo` publication).
4. Stage B formats latency: probe start to `formats` event with a non-empty list.
5. Subtitle discovery latency: switch on to language list, with and without known tracks.
6. Subtitle download latency: selection to `.srt` published (or muxed).
7. Download start latency: confirm tap to first progress event.
8. Cancellation latency: cancel tap to terminal state, plus confirmation that no engine process remains.
9. Memory: `adb shell dumpsys meminfo com.safi.safi_app` before and during two downloads.

Video set: public video, Short, long video (>1 h), manual captions, automatic captions only, no captions, restricted video.

## Honest summary

If a number is needed for a decision, it must come from the device run above. This report contains no invented values.
