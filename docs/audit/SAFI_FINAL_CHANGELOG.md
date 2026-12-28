# SAFI — Final Changelog (this round)

Baseline: the tree as delivered in the previous round. Changes made in this round:

1. `android/pubspec.yaml` — version `1.0.0+1` → `1.0.0+70`. Why: a locally built APK now has a versionCode above build 69, so it installs as an update. CI still overrides with the run number.
2. `README.md` — added a "Build, test, install" section (toolchain, exact commands, install-over-existing note) and a "Licensing status" section pointing at `SAFI_LICENSE_STATUS.md`. Documentation only.
3. `safi-changes-2026-12-28.patch` and `safi-final-changes.patch` — both patches copied into the project root so the ZIP carries the full history of changes.

No application behaviour changed in this round. The code fixes reported earlier (F1–F9 plus the FFmpeg marker fix) are all present and were re-verified by grepping the exact symbols; see `SAFI_FINAL_VERIFICATION.md`.

Not changed, awaiting approval: playback retry on a rejected signed URL; diagnostics URL redaction; the in-app licences screen.

## Build 71 (28 Dec 2026) — subtitles and waiting states

Subtitle download
- `subtitleOptions` asks the engine for the language the user saw (`translateTo`), not the source
  language, and converts to SRT instead of VTT, so the sidecar lands as `name.<lang>.srt`.
- Native side verifies before publishing: the file's language tag must match the requested one and
  the file must contain at least one cue. New outcomes `empty` and `wrong_language`; the MediaStore
  mime now follows the extension instead of always `text/vtt`.
- Third-party transcript service failures are classified (rate limited, server error, HTTP error,
  malformed, timeout, network) instead of collapsing into one "failed".
- Subtitle list is target-driven: a translated row is offered only when the engine marks a track
  translatable and the video does not already have that language. Translated rows read
  "مترجمة من العربية" as a second line.

Waiting states
- Cancel is a gold X with a 44x44 tap target in the preparing card, the search pill and the
  subtitle-check row, replacing the «إلغاء» text.
- Backdrop is a translucent scrim and a soft gradient instead of near-black; no BackdropFilter.
- The 🤌 gesture from the bundled Noto Emoji font (SIL OFL, `assets/fonts/NotoEmoji.ttf` and
  `OFL.txt`) breathes inside a gold halo; three gold dots pulse under the subtitle line.

Version: `1.0.0+71`.
