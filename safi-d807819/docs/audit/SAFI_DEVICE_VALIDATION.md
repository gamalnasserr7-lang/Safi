# SAFI — Device Validation

All 31 scenarios are **BLOCKED**: this environment has no Android device and no emulator, and no Android SDK to run one. Nothing here is marked PASS on the strength of source inspection or compilation.

Record for every row: device model, Android version, API level, network type, exact steps, expected, actual, logcat excerpt, PASS/FAIL/BLOCKED.

| # | Scenario | Expected result | Status |
|---|---|---|---|
| 1 | Download 1080p with < 1 GB free | File publishes fully or failure is reported and the file stays in app storage | BLOCKED |
| 2 | Two downloads with the same title | Second file gets " (1)"; saved path resolves to the real file; it opens | BLOCKED |
| 3 | Publish subtitles as a sidecar | Title.srt next to Title.mp4; player auto-loads it | BLOCKED |
| 4 | Embed subtitles into MP4 (mov_text) | One MP4 with a mov_text track, no .srt, plays normally | BLOCKED |
| 5 | Force-close during publication | No orphan .part/.ytdl after next launch; no half-published row | BLOCKED |
| 6 | Delete a downloaded file in the app | MediaStore row gone, file gone from Files | BLOCKED |
| 7 | Cancel during extraction (first 2 s) | Cancelled state, no file, no engine process left | BLOCKED |
| 8 | Cancel at 50% download | Cancelled; staging cleaned on next launch | BLOCKED |
| 9 | Cancel immediately before publication | Cancelled; nothing published | BLOCKED |
| 10 | Cancel from the notification shade | Same terminal state as in-app cancel | BLOCKED |
| 11 | Pause, kill the app, reopen, resume | Continues from the same staging file | BLOCKED |
| 12 | Network interrupted mid-download, then restored | Explicit message; resume works | BLOCKED |
| 13 | Two simultaneous downloads | Both progress; neither corrupts the other's staging | BLOCKED |
| 14 | Progressive metadata on a throttled network (3G) | Card fast, skeleton rows, formats fill without closing the sheet | BLOCKED |
| 15 | Restricted / age-gated video | Clear Arabic message; no infinite skeleton | BLOCKED |
| 16 | Switch to another video while a probe runs | New video wins; old probe stops; no error flash | BLOCKED |
| 17 | Open a cached video twice within a minute | Second open instant, same data | BLOCKED |
| 18 | Manual captions | Languages appear in the same frame, no waiting overlay | BLOCKED |
| 19 | Automatic captions only | Language labelled «تلقائي» | BLOCKED |
| 20 | No captions | «مفيش ترجمة في الفيديو ده.» only after a real answer | BLOCKED |
| 21 | Arabic translated captions | «العربية (مترجمة)» present; translated cues render with correct shaping | BLOCKED |
| 22 | Network loss during caption discovery | Failure line, never "no subtitles" | BLOCKED |
| 23 | Subtitle sync during playback and seeking | Cues follow playback; no crash on seek | BLOCKED |
| 24 | Cold-cache first-page latency | Record median/p95 per the measurement template | BLOCKED |
| 25 | Pagination to 60 results | No duplicates; state survives scrolling | BLOCKED |
| 26 | Search while a download runs | Search stays responsive | BLOCKED |
| 27 | Rapid query changes | Only the last query's results appear | BLOCKED |
| 28 | Update to a higher versionCode | Update card, download, signature check, install | BLOCKED |
| 29 | APK signed with a different key | Refused with the Arabic message | BLOCKED |
| 30 | Rotate the device on the sheet and downloads screen | State preserved; no duplicate overlays | BLOCKED |
| 31 | Background during download, then low-memory kill | Foreground service keeps the download; notification consistent | BLOCKED |

## How to run

1. Install the CI release APK (release-signed, versionCode from the build).
2. `adb logcat -c` before each scenario; capture `adb logcat -d` after.
3. For cancellation rows also check that no engine process survives: `adb shell ps -A | grep -i python`.
4. For storage rows use a device with a small free space, or fill it deliberately.
5. Mark any row that cannot be executed as BLOCKED, never as PASS.

## Priority if time is short

Rows 1, 2, 5, 7, 9, 10, 18, 20, 21 cover the paths where this round changed native code.