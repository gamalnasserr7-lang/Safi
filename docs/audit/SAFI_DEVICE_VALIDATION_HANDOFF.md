# SAFI — Device Validation Handoff (first installation)

The 31-scenario matrix stays BLOCKED until run on hardware. This is the short first-install checklist to run in order; each step says what evidence to collect if it fails.

Before installing: confirm the APK is the engine build (`unzip -l` shows `lib/arm64-v8a/libpython.zip.so`, `lib/arm64-v8a/libffmpeg.zip.so`, `res/raw/ytdlp`) and that `keytool -printcert -jarfile app-release.apk` shows `1E:DC:D9:9E:…:D2:E0:CF`.

1. **Launch.** Install over the existing app (no uninstall). Expect: app opens, no crash dialog, downloads history still there.
   Evidence if it fails: `adb logcat -d | grep -i safi` around launch; screenshot.
2. **Search.** Type «قهوة» and submit. Expect: results within a few seconds, no empty state.
   Evidence: timestamp before/after, screenshot, `adb logcat` for `InnerTube` lines in the diagnostics screen.
3. **Metadata and formats.** Tap the first result. Expect: sheet opens immediately with title and skeleton rows, then real quality rows fill in without the sheet closing.
   Evidence: screenshot of both states; time between them.
4. **1080p download.** Pick 1080p, start. Expect: progress moves, notification appears, file lands in Movies/Safi.
   Evidence: screenshot of the queue row; `adb shell ls -l /sdcard/Movies/Safi`.
5. **MediaStore publication.** Open the file from the app's history row and from Files. Expect: both open the same file, correct size.
   Evidence: screenshot; `adb shell content query --uri content://media/external/video/media --projection _display_name:_size`.
6. **Sidecar subtitles.** On a captioned video, switch subtitles on, pick a language, download with «ملف جنب الفيديو». Expect: `.srt` next to the video, player picks it up automatically.
7. **Embedded subtitles.** Same video, choose «جوّه الفيديو». Expect: single MP4, subtitles visible in the player, no `.srt`.
   Evidence: `ffprobe`-equivalent via the app's diagnostics or a player that lists tracks.
8. **Cancellation.** Start a download, cancel at ~50%. Expect: cancelled row, no file, and no engine process: `adb shell ps -A | grep -i python` returns nothing.
9. **Two simultaneous downloads.** Start two. Expect: both progress; neither file corrupt.
10. **Playback.** Tap a result's play row. Expect: video plays with subtitles if selected; no dead-end error.
11. **Update install.** Install the next CI build over this one. Expect: installs without uninstall, data intact, versionCode higher.

Collect for any failure: the in-app diagnostics export (Settings → diagnostics), `adb logcat -d`, the exact steps, and a screenshot. Do not reinstall or clear data before exporting — the diagnostics file is the only record of what the engine actually did.
