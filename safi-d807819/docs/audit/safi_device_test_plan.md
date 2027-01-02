# SAFI — Real Device Test Plan

Purpose: verify on hardware everything this sandbox could only compile. Targets: API 33, 34, 35 (one physical device plus emulators is enough to start).

Record for every row: device model, Android version, API level, network type, steps, expected, actual, logcat excerpt, pass/fail.

## A. MediaStore and storage (highest risk)
1. Download a 1080p video to a nearly full device (leave < 1 GB). Expected: no data loss; either the file publishes or the app reports failure and the file stays in app storage.
2. Two downloads with the same title in a row. Expected: second file gets " (1)", the saved path resolves to the real file, opening it works.
3. Download with subtitles as a sidecar. Expected: `Title.srt` next to `Title.mp4`, player auto-loads it.
4. Download with subtitles embedded. Expected: one MP4 containing a mov_text track, no separate `.srt`, video plays.
5. Force-close the app during publication (revoke nothing, just kill). Expected: no orphaned `.part`/`.ytdl` files after next launch; no half-published row visible in Files.
6. Delete a downloaded file from inside the app. Expected: MediaStore row removed, file gone from Files.

## B. Download lifecycle and cancellation
7. Cancel during extraction (first 2 s). Expected: row shows cancelled, no file, no process left (check with a process viewer or by CPU idle).
8. Cancel during download (50%). Expected: cancelled, staging cleaned on next launch.
9. Cancel after 99% but before publication. Expected: cancelled, nothing published.
10. Cancel from the notification shade. Expected: same terminal state as in-app cancel.
11. Pause, kill the app, reopen, resume. Expected: continues from the same staging file, no restart from zero.
12. Airplane mode mid-download, then restore. Expected: explicit network message, resume works.
13. Two simultaneous downloads. Expected: both progress, neither corrupts the other's staging.

## C. Metadata and probe
14. Paste a link with a slow network (throttle to 3G). Expected: card appears quickly from the fast path, skeleton rows, formats fill in without closing the sheet.
15. Open a restricted/age-gated video. Expected: clear Arabic message, no infinite skeleton.
16. Tap a second search result while the first is still probing. Expected: the new video wins, the old probe stops, no error flash on the new video.
17. Open the same video twice within a minute. Expected: second open is instant (cache), same data.

## D. Subtitles
18. Video with manual captions: switch on. Expected: languages in the same frame, no waiting overlay.
19. Video with automatic captions only: switch on. Expected: language labelled «تلقائي».
20. Video with no captions: switch on. Expected: «مفيش ترجمة في الفيديو ده.» only after a real answer, never before.
21. Arabic translated variant: choose «العربية (مترجمة)». Expected: translated cues on screen, correct Arabic shaping.
22. Turn the network off, then switch on. Expected: failure line, not "no subtitles".
23. Open the player, switch subtitles there. Expected: cues follow playback, no crash on seek.

## E. Search
24. First search on a cold cache: record time to first row.
25. Pagination to 60 results. Expected: no duplicates, no lost state after scrolling.
26. Search while a download runs. Expected: search stays responsive.
27. Rapid query changes. Expected: only the last query's results appear.

## F. Update and lifecycle
28. Publish a build with a higher versionCode, open the app. Expected: update card, download, signature check, install.
29. Try installing an APK signed with a different key. Expected: refused with the Arabic message.
30. Rotate the device on the sheet and on the downloads screen. Expected: state preserved, no duplicate overlays.
31. Background the app during a download, then low-memory kill. Expected: foreground service keeps the download, notification stays consistent.

## G. Measurements to take (no invented numbers)
For each of: first-page search latency, card latency (Stage A), formats latency (Stage B), subtitle discovery latency, subtitle download latency, download start latency, cancel latency, cold start time — record median and p95 over at least 5 runs on the same device, same network, same video set: public video, Short, long video, manual captions, auto captions only, no captions, restricted video.
