# صافي · Safi

A clean desktop and Android downloader for video and audio, built on
[yt-dlp](https://github.com/yt-dlp/yt-dlp). No ads, no accounts, no trackers.

- **`desktop/`** — Electron app for Windows. Ships as an NSIS installer and a
  portable `.exe`.
- **`android/`** — Flutter app for Android, built as an APK.
- **`.github/workflows/build.yml`** — one push builds both and attaches them to a
  release when you push a `v*` tag.

Both builds carry their own engine. The desktop app packages `yt-dlp`, `ffmpeg`
and `deno` inside its resources, so it runs on a Windows machine with none of
them installed and nothing on `PATH`. The Android app bundles `yt-dlp` and
`ffmpeg` through `youtubedl-android`.

## Get the apps

Open **Releases** and take two files: `Safi-Setup-<version>.exe` and
`app-release.apk`. If there is no release yet, run the workflow and download the
`safi-windows` and `safi-apk` artifacts.

Windows will show a SmartScreen warning because the installer is not signed with
a paid certificate: **More info → Run anyway**. Android asks you to allow
installing from an unknown source.

## Build it

Windows desktop (needs Node 22+):

```bash
cd desktop
npm install
npm run dev        # development
npm run dist:win   # installer + portable exe into desktop/release
```

`dist:win` first runs `node scripts/fetch-binaries.mjs`, which downloads
`yt-dlp.exe`, `ffmpeg.exe`, `ffprobe.exe` and `deno.exe` into
`desktop/resources/bin`. Those binaries are never committed; the folder is
gitignored and the Windows CI job fetches them on every run.

Android (needs Flutter 3.50.4):

```bash
cd android
flutter pub get
flutter test
flutter build apk --release
```

## Licensing

- `desktop/` — MIT.
- `android/` — GPL-3.0, because `youtubedl-android` is GPL-3.0. That is why this
  repository has to stay public if the APK is shared. The full license text is in
  [`LICENSE`](LICENSE).

The Arabic quick-start for both paths is in [`run-safi-ar.md`](run-safi-ar.md).
