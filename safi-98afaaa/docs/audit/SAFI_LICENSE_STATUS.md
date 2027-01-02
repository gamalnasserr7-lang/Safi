# SAFI — License Status

Confirmed against the actual artifacts on 28 December 2026.

## Correction to the earlier report

The repository **already contains the GPLv3 text** at `LICENSE` (232 lines, GNU GPL v3). The previous audit said no licence file existed; that was wrong. What is genuinely missing is a third-party NOTICE and an in-app licences screen.

## Confirmed facts

- `io.github.junkfood02.youtubedl-android:library:0.18.1` — Maven POM declares `<name>GPL-3.0 license</name>`; upstream LICENSE is GPLv3.
- `io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1` — the packaged archive contains `usr/lib/libavcodec.so.61`, which reports `libavcodec license: GPL version 3 or later`, with 40 x264/x265 references. A GPLv3 FFmpeg build, not LGPL.
- yt-dlp payload (`res/raw/ytdlp`) — public domain (Unlicense).
- CPython (`libpython.zip.so`) — PSF License. QuickJS (`libqjs.so`) — MIT.
- Flutter packages used (url_launcher, shared_preferences, video_player, webview_flutter) — BSD-3-Clause, per the LICENSE files in the pub cache.

## What is still owed for distribution

1. A `THIRD_PARTY_NOTICES` file listing the above with versions and upstream URLs.
2. An in-app licences screen (Settings → «الترخيص») showing the same list. **This is a UI addition and needs the owner's approval.**
3. A statement in the README/release notes that the app is distributed under GPLv3 (the licence file is already there; the statement is not).

## Options (unchanged, decision is the owner's)

- **Option A** — keep the engine, add the notices and the licences screen. Cost: hours. Effect: the app is distributed under GPLv3, which is already implied by the licence file in the repo and by linking GPLv3 code.
- **Option B** — replace the engine to escape GPLv3. Cost: weeks; the wrapper is GPLv3 regardless, so only a full replacement (different runtime, new plugin surface, re-testing every download path) would help.

For this personal testing build neither option is applied. Nothing here claims the app is legally cleared for public distribution, and no licence was chosen on the owner's behalf.
