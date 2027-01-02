# SAFI — License Audit (P0)

Evidence gathered on 28 December 2026 by downloading the exact artifacts the app depends on and inspecting them. No claim here is a guess; every confirmed item names where it came from.

## 1. Confirmed dependency inventory

Android (Gradle, `android/android/app/build.gradle.kts`):
- `io.github.junkfood02.youtubedl-android:library:0.18.1`
  - POM at `repo1.maven.org/maven2/io/github/junkfood02/youtubedl-android/library/0.18.1/library-0.18.1.pom` declares `<name>GPL-3.0 license</name>`.
  - The project LICENSE file (fetched from GitHub) is GNU GPL v3.
  - Contains `res/raw/ytdlp` (the yt-dlp payload, public domain / Unlicense), `jni/*/libpython.zip.so` (CPython, PSF License), `jni/*/libqjs.so` (QuickJS, MIT).
- `io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1`
  - Contains `jni/*/libffmpeg.zip.so` (184 files, ~75 MB extracted per ABI), `libffmpeg.so`, `libffprobe.so`.
  - Extracted archive contains only `usr/lib` — **no `usr/bin` directory** (relevant to the bug fixed this round).
  - `usr/lib/libavcodec.so.61` reports `libavcodec license: GPL version 3 or later` and contains x264/x265 references (40 matches). FFmpeg 7.1.x libraries.
  - Conclusion: the bundled FFmpeg is a **GPLv3 build with GPL-only encoders enabled**, not an LGPL build.

Flutter/Dart (`android/pubspec.yaml`, LICENSE files read from the pub cache):
- `url_launcher`, `shared_preferences`, `video_player`, `webview_flutter` — all "Copyright 2013 The Flutter Authors", BSD-3-Clause style license.

Desktop (`desktop/`): Electron + Node only; no GPL component.

## 2. What this means for distribution

The APK links GPLv3 code in two independent places: the wrapper library, and the FFmpeg build itself. Distributing the APK to anyone therefore carries GPLv3 obligations for the combined work:

1. Ship the full GPLv3 license text with the app (and in the repository).
2. State that the app is licensed under GPLv3 and identify modifications made to GPL-covered components (the wrapper and FFmpeg are used unmodified; the app code is the modification layer).
3. Provide corresponding source for the GPL-covered work, or a written offer valid for three years. The app's own source is public on GitHub, which covers the app side; the wrapper and FFmpeg sources are upstream projects whose exact build configuration must be named.
4. Keep copyright notices intact; do not add restrictions that conflict with GPLv3.
5. If the FFmpeg binaries were built with GPL-only parts (confirmed above), the GPLv3 analysis holds even if the wrapper were replaced by an LGPL one.

This is not legal advice and it is not a decision. It is the factual position of the current dependency set.

## 3. Option A — keep the engine, ship the compliance package

Files/changes required:
- `LICENSE` at repository root with the full GPLv3 text.
- `NOTICE` listing: youtubedl-android (GPL-3.0, upstream URL + version 0.18.1), FFmpeg (GPLv3 build, version reported by `libavcodec.so.61`, upstream URL), yt-dlp (Unlicense), CPython (PSF), QuickJS (MIT), Flutter packages (BSD-3-Clause).
- `THIRD_PARTY_NOTICES.md` with the same list, generated from the Gradle dependency tree, kept in sync when versions change.
- An in-app "التراخيص" screen reachable from Settings, showing the same list (text only; no links required). This is a UI change and needs the owner's approval.
- A short section in `README` stating the app is GPLv3 and where the source lives.
- Release notes carrying the same statement.

Engineering cost: low (documents + one screen). Functional risk: none. Obligation: the app becomes GPLv3 as a whole, which the owner must accept — it means anyone may redistribute modified versions.

## 4. Option B — change the engine to escape GPLv3

Realistic paths:
- An LGPL FFmpeg build (no x264/x265). Requires rebuilding FFmpeg for four ABIs and repackaging the wrapper: the wrapper's own license is still GPL-3.0, so this only helps if the wrapper is replaced too.
- A different wrapper (e.g. calling a Python runtime with a separately distributed yt-dlp). yt-dlp is public domain, but the Android Python packaging used here (`chaquopy`-style or a hand-rolled runtime) has its own license and engineering cost, and the current plugin API (progress events, cancellation by process id) would have to be rebuilt.
- Dropping FFmpeg entirely and relying on server-side merging: not possible without a backend, which the owner has ruled out.

Engineering cost: high (weeks, plus re-testing every download, merge, audio conversion and subtitle mux path). Functional risk: high. Benefit: the app could be distributed under a non-GPL license.

## 5. Facts vs assumptions

Confirmed: wrapper license (POM + LICENSE), FFmpeg build license (binary strings), yt-dlp license, Python/QuickJS presence, Flutter package licenses, absence of `usr/bin` in the FFmpeg archive.
Not confirmed: the exact FFmpeg configure line (not embedded in the shipped binaries in a readable form); whether the owner intends commercial distribution; whether the Play Store is a target (it is not, today — the app ships via GitHub releases).

## 6. Recommendation

Option A. It costs a few documents and one settings screen, keeps every working behaviour, and matches how the app is actually distributed (public GitHub repository, public APK). Option B is only worth considering if the owner wants a non-GPL license, and that is his call, not an engineering one.

Decision required from the owner before any public release. Nothing was changed for this.
