# Safi (صافي)

A clean desktop downloader for video and audio, built on [yt-dlp](https://github.com/yt-dlp/yt-dlp).

Paste a link, read the formats the site offers, pick a quality, and download it to your computer.
No ads, no accounts, no trackers, no bundled offers.

![Safi, with a link loaded](docs/screenshot-filled.png)

![Safi, downloads view](docs/screenshot-downloads.png)

## What it does

- Paste a link from YouTube, Facebook, TikTok, Instagram, X, Vimeo or any of the ~1000 sites yt-dlp supports.
- The layout follows the downloader apps people already know: a search bar on top, a rail with **تنزيل** and **المكتبة**,
  and a download sheet that lists audio and video options as tiles with the size on each one.
- The interface is Arabic (RTL) with the same identity as the Android build: an eight-point star lattice in gold over
  charcoal-green, the gold Safi wordmark, and the tagline «صلي على النبي». The no-ads, no-tracking fact lives in the
  About panel behind the info button at the bottom of the rail, so it is still stated plainly.
- **Fetch** reads the media with `yt-dlp -J` and shows the title, uploader, thumbnail and duration.
- Pick a quality from the heights the site actually offers (144p up to 4K when available), or switch to **Audio** and get MP3 320/192/128 or M4A without re-encoding.
- Choose the folder, press **Download**, and follow the progress bar with speed, ETA and size.
- Cancel mid-download at any time; the app kills the yt-dlp process cleanly.

## Requirements

The packaged app needs nothing: no yt-dlp, no ffmpeg, no Node, nothing on `PATH`.
`yt-dlp`, `ffmpeg` and `deno` travel inside it (see Packaging below).

To run it from source you need **Node.js 22+**, and yt-dlp/ffmpeg either on your
PATH or fetched into `resources/bin`:

```bash
node scripts/fetch-binaries.mjs   # yt-dlp, ffmpeg, deno -> resources/bin
```

If nothing is found, the app says so on screen in Arabic with the install
commands instead of failing silently, and it warns before an MP3 download when
ffmpeg is missing.

### YouTube

yt-dlp solves YouTube's JavaScript challenges with an external runtime. The app
passes `--js-runtimes` itself: the bundled `deno` when present, otherwise a
`node` on PATH that is 22.0.0 or newer. If a pip/pipx build of yt-dlp is the one
in use, it also allows `--remote-components ejs:github`, which is how yt-dlp gets
those scripts when the executable does not carry them.

## Run it

```bash
npm install
npm run dev      # Vite dev server + Electron window with hot reload
```

Production build:

```bash
npm run build    # bundles the renderer into dist/
npm start        # builds, then opens the desktop window
```

> Note: some npm setups skip Electron's binary download. If `npm start` reports a missing
> Electron binary, run `node node_modules/electron/install.js` once.

## Packaging

```bash
npm run dist:win
```

That runs `scripts/fetch-binaries.mjs`, builds the renderer, then packages with
electron-builder using `electron-builder.yml`:

- `Safi-Setup-<version>.exe` — NSIS installer, per-user, choose the folder.
- `Safi-Portable-<version>.exe` — single file, no install.
- `appId: app.safi.downloader`, product name `Safi`, icon `build/icon.ico`.

`resources/bin` is copied to `resources/bin` inside the installed app
(`extraResources`), and `main.cjs` points the engine at it, so the packaged build
prefers the bundled binaries over anything on PATH.

The binaries are downloaded at build time and never committed; `resources/bin` is
gitignored. The Windows job in `.github/workflows/build.yml` does the same steps
on `windows-latest`.

## Project layout

```
electron/
  main.cjs            window, IPC handlers, download job manager
  preload.cjs         the only bridge the UI gets (contextBridge)
  ytdlp.cjs           binary discovery (bundled first, then PATH), probing, arguments, progress
  blocked-sources.cjs domain list the app refuses (one file, easy to extend)
src/
  App.jsx             state machine: probe -> choose -> download, plus the view switch
  components/         side rail, top search bar, site chips, format sheet, downloads list, notices
  lib/                byte/time formatting and quality derivation
scripts/
  dev.mjs             starts Vite, then Electron
  screenshot.mjs      dev helper: renders the real window to a PNG
  fetch-binaries.mjs  downloads yt-dlp, ffmpeg and deno into resources/bin
build/
  icon.ico, icon.png  app icon used by the installer and the window
electron-builder.yml  installer + portable exe configuration
```

## Security notes

These are built in, not bolted on:

- **Renderer is locked down.** `contextIsolation: true`, `nodeIntegration: false`, `sandbox: true`.
  The renderer has no Node access at all; `preload.cjs` exposes a fixed list of named methods
  (`status`, `probe`, `chooseFolder`, `download`, `cancel`, `openFolder`, plus four event
  subscriptions) and nothing else. Checked at runtime: `window.require`, `window.process` and
  `window.module` are all `undefined` inside the renderer.
- **Strict CSP.** `index.html` sets `default-src 'self'` with no `unsafe-eval`; the app loads no
  remote scripts, fonts or frames. Thumbnails are the only remote images, and only over https.
- **No shell.** yt-dlp is started with `spawn(bin, argsArray, { shell: false })`. The URL is parsed
  with `new URL()` and must be `http:` or `https:` before it reaches the process, so a pasted
  string can never become a shell command or an argument yt-dlp did not expect.
- **No traversal from titles.** Output stays in the folder you pick (`-P <folder>`), yt-dlp's
  filename template is fixed by the app, and `--windows-filenames` strips separators and reserved
  characters from titles. A title like `../../etc/passwd` becomes a plain filename inside that folder.
- **No telemetry, no analytics, no auto-update.** The app makes no network requests of its own;
  the only traffic is yt-dlp talking to the site you pasted.
- **No secrets in the repo.** Nothing is read from the environment except optional
  `YTDLP_PATH` / `FFMPEG_PATH` overrides for unusual installs.
- **Navigation is pinned.** `will-navigate` and `setWindowOpenHandler` block the window from
  leaving the app; external links open in the system browser.

### What a hostile link can and cannot do

A malicious link could make yt-dlp fetch that URL and fail, and its error text is shown back to
you. It cannot run shell commands, cannot escape the renderer sandbox, cannot read your files
through the UI, and cannot write outside the folder you chose. The residual risk sits in yt-dlp
itself (it is a large parser for untrusted media metadata), which is why it is invoked with a
minimal, fixed argument set and kept up to date.

## Refused sources

`electron/blocked-sources.cjs` holds a short list of known adult domains. The app checks the pasted
link's host against that list and refuses it with a clear message. It does **not** inspect, sample
or classify video content, and it never asks a server what a link contains. Add a bare domain to
extend the list; subdomains are covered automatically.

## Deliberately not included

Ads, sponsored rows, upsells, usage analytics, crash reporting, auto-updates and account sign-in.
The window shows only what you asked for.
