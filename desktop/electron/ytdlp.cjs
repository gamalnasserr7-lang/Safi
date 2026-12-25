'use strict';

// Everything that knows how to talk to yt-dlp lives here.
// yt-dlp is always started with an argument array and shell:false, so a URL
// pasted by the user can never be interpreted by a shell.

const { spawn, spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const IS_WIN = process.platform === 'win32';

function unique(list) {
  return [...new Set(list.filter(Boolean))];
}

// The packaged app ships its own yt-dlp, ffmpeg and deno in resources/bin, so it
// works on a machine with none of them installed. Those come first; PATH and the
// usual install locations stay as the fallback for running from source.
let bundledDir = null;

function setBundledDir(dir) {
  bundledDir = dir || null;
  cachedToolchain = null;
  cachedNode = null;
  cachedHelp = null;
}

function bundled(name) {
  if (!bundledDir) return [];
  return [path.join(bundledDir, IS_WIN ? `${name}.exe` : name)];
}

function ytdlpCandidates() {
  const home = os.homedir();
  const appData = process.env.APPDATA || '';
  const localAppData = process.env.LOCALAPPDATA || '';
  return unique([
    ...bundled('yt-dlp'),
    process.env.YTDLP_PATH,
    IS_WIN ? 'yt-dlp.exe' : 'yt-dlp',
    '/opt/homebrew/bin/yt-dlp',
    '/usr/local/bin/yt-dlp',
    '/usr/bin/yt-dlp',
    '/snap/bin/yt-dlp',
    path.join(home, '.local', 'bin', 'yt-dlp'),
    path.join(home, 'bin', 'yt-dlp'),
    path.join(home, 'Library', 'Python', '3.12', 'bin', 'yt-dlp'),
    path.join(home, 'Library', 'Python', '3.11', 'bin', 'yt-dlp'),
    localAppData && path.join(localAppData, 'Microsoft', 'WinGet', 'Links', 'yt-dlp.exe'),
    appData && path.join(appData, 'Python', 'Scripts', 'yt-dlp.exe'),
    'C:\\ProgramData\\chocolatey\\bin\\yt-dlp.exe',
  ]);
}

function ffmpegCandidates() {
  const home = os.homedir();
  return unique([
    ...bundled('ffmpeg'),
    process.env.FFMPEG_PATH,
    IS_WIN ? 'ffmpeg.exe' : 'ffmpeg',
    '/opt/homebrew/bin/ffmpeg',
    '/usr/local/bin/ffmpeg',
    '/usr/bin/ffmpeg',
    '/opt/instinct/media/bin/ffmpeg',
    path.join(home, '.local', 'bin', 'ffmpeg'),
    'C:\\ProgramData\\chocolatey\\bin\\ffmpeg.exe',
  ]);
}

function nodeCandidates() {
  return unique([
    process.env.SAFI_NODE,
    IS_WIN ? 'node.exe' : 'node',
    '/opt/homebrew/bin/node',
    '/usr/local/bin/node',
    '/usr/bin/node',
    'C:\\Program Files\\nodejs\\node.exe',
  ]);
}

function firstWorking(candidates, args, timeout = 8000) {
  for (const candidate of candidates) {
    if (candidate.includes(path.sep) && !fs.existsSync(candidate)) continue;
    try {
      const out = spawnSync(candidate, args, {
        timeout,
        windowsHide: true,
        encoding: 'utf8',
        stdio: ['ignore', 'pipe', 'pipe'],
      });
      if (out.error) continue;
      if (out.status !== 0) continue;
      const text = `${out.stdout || ''}`.trim().split('\n')[0].trim();
      if (text) return { bin: candidate, text };
    } catch {
      // keep looking
    }
  }
  return null;
}

let cachedToolchain = null;

function resolveToolchain(force = false) {
  if (cachedToolchain && !force) return cachedToolchain;
  const yt = firstWorking(ytdlpCandidates(), ['--version']);
  const ff = firstWorking(ffmpegCandidates(), ['-version']);
  cachedToolchain = {
    ytdlp: yt ? { bin: yt.bin, version: yt.text } : null,
    ffmpeg: ff ? { bin: ff.bin } : null,
  };
  return cachedToolchain;
}

let cachedNode = null;

// yt-dlp runs its YouTube challenge scripts in an external JS runtime. Only
// deno is on by default, and node is only accepted from 22.0.0 up, so we look
// for a usable node before asking yt-dlp to use one.
function findNode() {
  if (cachedNode) return cachedNode;
  const hit = firstWorking(nodeCandidates(), ['--version'], 5000);
  if (!hit) {
    cachedNode = { bin: null, version: null, ok: false };
    return cachedNode;
  }
  const match = /(\d+)\.(\d+)\.(\d+)/.exec(hit.text);
  const major = match ? Number(match[1]) : 0;
  cachedNode = {
    bin: hit.bin,
    version: match ? `${match[1]}.${match[2]}.${match[3]}` : hit.text,
    ok: major >= 22,
  };
  return cachedNode;
}

let cachedHelp = null;

// Older yt-dlp builds do not know --js-runtimes and would exit on the unknown
// flag, so the option is only passed when the installed build lists it.
function supportsJsRuntimes(bin) {
  if (!bin) return false;
  if (cachedHelp && cachedHelp.bin === bin) return cachedHelp.supported;
  let supported = false;
  try {
    const out = spawnSync(bin, ['--help'], {
      timeout: 12000,
      windowsHide: true,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    supported = !out.error && /--js-runtimes/.test(`${out.stdout || ''}${out.stderr || ''}`);
  } catch {
    supported = false;
  }
  cachedHelp = { bin, supported };
  return supported;
}

function bundledDeno() {
  if (!bundledDir) return null;
  const candidate = path.join(bundledDir, IS_WIN ? 'deno.exe' : 'deno');
  return fs.existsSync(candidate) ? candidate : null;
}

function jsRuntimeArgs(bin) {
  if (!bin) return [];
  if (!supportsJsRuntimes(bin)) return [];
  // A bundled deno is the one to use: it ships next to the bundled yt-dlp, and
  // naming its folder means it is found even when it is not on PATH.
  const deno = bundledDeno();
  if (deno) return ['--js-runtimes', `deno:${path.dirname(deno)}`];
  if (!findNode().ok) return [];
  return ['--js-runtimes', 'node'];
}

// Official builds ship the yt-dlp-ejs solver scripts inside the executable.
// pip, pipx and brew installs do not, so those may fetch them from the project's
// own GitHub (yt-dlp's documented route). A probe that YouTube rejects for a
// missing script flips this on for the rest of the session.
let ejsRemote = false;

function looksLikePipBuild(bin) {
  return /[\\/](Python|python3|pipx)[\\/]|\.local[\\/]bin|homebrew|Cellar/i.test(String(bin || ''));
}

function ejsArgs(bin) {
  return ejsRemote || looksLikePipBuild(bin) ? ['--remote-components', 'ejs:github'] : [];
}

function ejsRetryWorthTrying(text) {
  return /ejs|javascript runtime|js runtime|nsig|n-sig|challenge|signature extraction/i.test(
    String(text || '')
  );
}

function distributionLabel(bin) {
  if (!bin) return null;
  if (/WinGet[\\/]/i.test(bin)) return 'official exe (winget)';
  if (/chocolatey/i.test(bin)) return 'official exe (chocolatey)';
  if (looksLikePipBuild(bin)) return 'python (pip / pipx / brew)';
  return IS_WIN ? 'exe' : 'binary';
}

function toolchainStatus(force = false) {
  const { ytdlp, ffmpeg } = resolveToolchain(force);
  const node = findNode();
  const isBundled = Boolean(
    bundledDir && ytdlp?.bin && path.resolve(ytdlp.bin).startsWith(path.resolve(bundledDir))
  );
  return {
    available: Boolean(ytdlp),
    version: ytdlp?.version ?? null,
    bin: ytdlp?.bin ?? null,
    distribution: ytdlp ? (isBundled ? 'bundled with Safi' : distributionLabel(ytdlp.bin)) : null,
    ffmpeg: Boolean(ffmpeg),
    ffmpegBin: ffmpeg?.bin ?? null,
    nodeVersion: node.version,
    nodeOk: node.ok,
    bundled: isBundled,
    deno: Boolean(bundledDeno()),
    jsRuntime: Boolean(ytdlp) && supportsJsRuntimes(ytdlp.bin) && Boolean(bundledDeno() || node.ok),
    ejsRemote: Boolean(ytdlp) && (ejsRemote || looksLikePipBuild(ytdlp.bin)),
    platform: process.platform,
  };
}

function assertHttpUrl(raw) {
  let parsed;
  try {
    parsed = new URL(String(raw || '').trim());
  } catch {
    throw new Error('That does not look like a link. Paste a full URL starting with https://');
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new Error('Only http and https links are supported.');
  }
  return parsed.toString();
}

// Turn one raw yt-dlp format entry into the small shape the UI needs.
function normalizeFormat(f) {
  const hasVideo = Boolean(f.vcodec) && f.vcodec !== 'none';
  const hasAudio = Boolean(f.acodec) && f.acodec !== 'none';
  const size = f.filesize ?? f.filesize_approx ?? null;
  return {
    id: String(f.format_id),
    ext: f.ext || '',
    kind:
      hasVideo && hasAudio
        ? 'both'
        : hasVideo
          ? 'video'
          : hasAudio
            ? 'audio'
            : f.vcodec == null && f.acodec == null
              ? 'unknown'
              : 'other',
    height: f.height ?? null,
    width: f.width ?? null,
    fps: f.fps ?? null,
    vcodec: f.vcodec ?? null,
    acodec: f.acodec ?? null,
    abr: f.abr ?? null,
    tbr: f.tbr ?? null,
    filesize: size,
    note: f.format_note || f.resolution || '',
    protocol: f.protocol || '',
  };
}

function normalizeInfo(info) {
  const formats = Array.isArray(info.formats) ? info.formats.map(normalizeFormat) : [];
  const requested = info.requested_formats?.map(normalizeFormat) ?? null;
  return {
    id: info.id ?? '',
    title: info.title || info.fulltitle || 'Untitled',
    uploader: info.uploader || info.channel || info.creator || '',
    duration: info.duration ?? null,
    thumbnail: info.thumbnail || info.thumbnails?.at(-1)?.url || null,
    webpageUrl: info.webpage_url || '',
    extractor: info.extractor_key || info.extractor || '',
    live: Boolean(info.is_live),
    formats,
    requested,
  };
}

// Reads media metadata with `yt-dlp -J` and returns a normalized object.
function probe(url, { timeoutMs = 60000 } = {}) {
  const { ytdlp } = resolveToolchain();
  if (!ytdlp) {
    const err = new Error(
      'yt-dlp مش مثبّت على الجهاز (أو مش على الـPATH). ثبّته وبعدها اضغط «جرّب تاني».'
    );
    err.code = 'YTDLP_MISSING';
    return Promise.reject(err);
  }

  let target;
  try {
    target = assertHttpUrl(url);
  } catch (e) {
    return Promise.reject(e);
  }

  const base = [...jsRuntimeArgs(ytdlp.bin), '-J', '--no-playlist', '--no-warnings'];

  return runProbe(ytdlp.bin, [...base, ...ejsArgs(ytdlp.bin), target], timeoutMs).catch((error) => {
    // YouTube refuses the read when its challenge scripts are missing. Ask for
    // them once, then keep the setting for the downloads that follow.
    if (!ejsRemote && ejsRetryWorthTrying(error.raw || error.message)) {
      ejsRemote = true;
      return runProbe(ytdlp.bin, [...base, ...ejsArgs(ytdlp.bin), target], timeoutMs);
    }
    throw error;
  });
}

function runProbe(bin, args, timeoutMs) {
  return new Promise((resolve, reject) => {
    const child = spawn(bin, args, {
      shell: false,
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'pipe'],
    });

    let stdout = '';
    let stderr = '';
    let killedByTimeout = false;
    const timer = setTimeout(() => {
      killedByTimeout = true;
      child.kill('SIGKILL');
    }, timeoutMs);

    child.stdout.on('data', (d) => {
      stdout += d.toString();
      if (stdout.length > 32 * 1024 * 1024) child.kill('SIGKILL');
    });
    child.stderr.on('data', (d) => {
      stderr += d.toString();
    });

    child.on('error', (e) => {
      clearTimeout(timer);
      reject(new Error(`مش قادر أشغّل yt-dlp: ${e.message}`));
    });

    child.on('close', (code) => {
      clearTimeout(timer);
      if (killedByTimeout) return reject(new Error('yt-dlp اتأخر في الرد. جرّب تاني.'));
      if (code !== 0) {
        const message = cleanError(stderr || stdout) || `yt-dlp exited with code ${code}`;
        const err = new Error(message);
        err.raw = (stderr || '').trim();
        return reject(err);
      }
      try {
        const info = JSON.parse(stdout);
        if (info._type === 'playlist' && Array.isArray(info.entries) && info.entries[0]) {
          return resolve(normalizeInfo(info.entries[0]));
        }
        resolve(normalizeInfo(info));
      } catch {
        reject(new Error('yt-dlp رجّع بيانات مش مفهومة.'));
      }
    });
  });
}

// Turns the failures people actually hit into one Arabic line that says what to
// do about it. The raw yt-dlp text still travels with the error for the details
// panel.
function explainError(text) {
  const haystack = String(text || '');
  if (!haystack) return null;
  if (/ffmpeg|ffprobe/i.test(haystack)) {
    return 'الملف ده محتاج ffmpeg للدمج أو التحويل. ثبّته بالأمر: winget install Gyan.FFmpeg (ويندوز) أو brew install ffmpeg (ماك)، وبعدها اقفل التطبيق وافتحه تاني.';
  }
  if (/ejs|javascript runtime|js runtime|nsig|n-sig|signature extraction/i.test(haystack)) {
    return 'يوتيوب محتاج مشغّل JavaScript (Node 22 أو أحدث) وملفات EJS. ثبّت Node 22 وافتح التطبيق تاني، وبعدها اضغط «جرّب تاني».';
  }
  if (/Sign in to confirm|not a bot|cookies/i.test(haystack)) {
    return 'يوتيوب رافض الطلب من الشبكة دي (بيطلب تأكيد إنك مش بوت). جرّب شبكة تانية، أو استنى شوية وجرّب تاني.';
  }
  if (/HTTP Error 429|Too Many Requests/i.test(haystack)) {
    return 'السايت رافض الطلبات الكتيرة دلوقتي. استنى دقايق وجرّب تاني.';
  }
  return null;
}

// Strip yt-dlp's noise so the UI shows one readable line.
function cleanError(text) {
  const lines = String(text || '')
    .split('\n')
    .map((l) => l.trim())
    .filter(Boolean)
    .filter((l) => !l.startsWith('Permission error while accessing modules'))
    .filter((l) => !l.startsWith('Deprecated Feature'))
    .filter((l) => !l.startsWith('WARNING:'));
  const errorLine = lines.find((l) => l.startsWith('ERROR:'));
  return (errorLine || lines[0] || '').replace(/^ERROR:\s*/, '');
}

const VIDEO_HEIGHTS = [4320, 2160, 1440, 1080, 720, 480, 360, 240];

function videoFormatSelector(height) {
  if (!height || height === 'best') return 'bv*+ba/b';
  const h = Number(height);
  if (!Number.isFinite(h)) return 'bv*+ba/b';
  // Prefer a video-only stream up to the chosen height, muxed with the best
  // audio. Falls back to a progressive format, then to anything at all.
  return `bv*[height<=${h}]+ba/b[height<=${h}]/bv*[height<=${h}]/b`;
}

function audioQualityArgs(format, quality) {
  const target = String(format || 'mp3').toLowerCase();
  const args = ['-x', '--audio-format', target === 'm4a' ? 'm4a' : target];
  if (target === 'mp3') {
    const kbps = Number(quality) || 192;
    args.push('--audio-quality', `${kbps}K`);
  } else {
    args.push('--audio-quality', '0');
  }
  return args;
}

const PROGRESS_TEMPLATE =
  'download:__P|%(progress.status)s|%(progress.downloaded_bytes)s|%(progress.total_bytes)s|' +
  '%(progress.total_bytes_estimate)s|%(progress.speed)s|%(progress.eta)s';

// Builds the download argv. Pure function so the main process stays thin.
function safeFormatId(value) {
  const id = String(value || '').trim();
  return /^[A-Za-z0-9_.-]{1,40}$/.test(id) ? id : null;
}

function buildDownloadArgs({
  url,
  mode,
  height,
  formatId,
  audioFormat,
  audioQuality,
  folder,
  ffmpegBin,
  ytdlpBin,
}) {
  const target = assertHttpUrl(url);
  const args = [target];

  // Same runtime settings the probe used, so a read that worked also downloads.
  args.push(...jsRuntimeArgs(ytdlpBin), ...ejsArgs(ytdlpBin));

  args.push('--newline', '--no-colors', '--no-playlist', '--progress');
  args.push('--progress-template', PROGRESS_TEMPLATE);
  args.push('--print', 'after_move:__FILE__%(filepath)s');
  args.push('--no-simulate');
  args.push('--windows-filenames');
  args.push('--trim-filenames', '160');
  args.push('-P', folder);
  args.push('-o', '%(title)s [%(id)s].%(ext)s');

  if (mode === 'audio') {
    args.push(...audioQualityArgs(audioFormat, audioQuality));
  } else {
    // A specific format id is used when the site reports a single muxed stream
    // (no separate video/audio codecs). Otherwise pick by height.
    const explicit = safeFormatId(formatId);
    args.push('-f', explicit || videoFormatSelector(height));
    args.push('--merge-output-format', 'mp4');
  }

  if (ffmpegBin && ffmpegBin.includes(path.sep)) {
    args.push('--ffmpeg-location', path.dirname(ffmpegBin));
  }

  return args;
}

module.exports = {
  VIDEO_HEIGHTS,
  setBundledDir,
  safeFormatId,
  assertHttpUrl,
  buildDownloadArgs,
  cleanError,
  explainError,
  findNode,
  distributionLabel,
  ejsArgs,
  jsRuntimeArgs,
  probe,
  resolveToolchain,
  toolchainStatus,
  videoFormatSelector,
};
