# SAFI — Changelog (this round only)

Baseline for this round: the working tree as it stood at the previous report (8:32). One code change was made; everything else was investigation or documentation.

## Code changed

`android/android/app/src/main/kotlin/com/safi/safi_app/YtdlpPlugin.kt` — `prepareFfmpeg()`
- What: the "already extracted" marker is now `usr/lib/libavcodec.so*`; the old `usr/bin/ffmpeg*` check is kept as a fallback.
- Why: the shipped `libffmpeg.zip.so` (extracted from `ffmpeg-0.18.1.aar` during this audit) contains only `usr/lib` and no `usr/bin`. The old marker therefore never matched, so every app start deleted and re-extracted ~75 MB. Defect found by inspecting the actual artifact, not by reading code alone.
- Finding: H6.
- Test: Kotlin compile over all 27 sources, clean. Device effect (faster cold start, one extraction instead of one per launch) is not measurable here and is listed as unverified.
- Patch: `safi-final-changes.patch` (19 lines, this file only).

## Not changed, by design

- Licensing (H5): no code or license files added. Owner decision required; options in `SAFI_LICENSE_AUDIT.md`.
- Playback retry on a rejected signed URL (M5): design only, because it changes what the user sees.
- URL redaction in diagnostics (L1): design only, same reason.
- Per-hop redirect validation (M6): analysis only; not achievable through the current library API.

## Verification run this round

analyze 0 warnings / 0 errors / 68 infos; flutter test 386 tests in 54 files green; desktop validator 4 pass / 0 fail; kotlinc over 27 Kotlin sources clean. Not run: Android release build, device scenarios, live player endpoint.
