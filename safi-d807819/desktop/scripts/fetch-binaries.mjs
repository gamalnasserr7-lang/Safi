// Downloads the binaries the packaged app ships with, so an installed Safi
// needs nothing on the user's machine: no yt-dlp, no ffmpeg, no Node, no PATH.
//
// They are fetched here, at build time, and never committed. The GitHub Actions
// workflow runs this before packaging; a developer runs it once before
// `npm run dist:win`.
//
//   node scripts/fetch-binaries.mjs                 # this machine's platform
//   node scripts/fetch-binaries.mjs --target win32  # what CI uses
//   node scripts/fetch-binaries.mjs --check         # only verify the URLs
//   node scripts/fetch-binaries.mjs --skip-deno     # yt-dlp + ffmpeg only
//
// Every failure prints the step, the URL and the reason, and exits non-zero, so
// a red CI step says what broke without needing the rest of the log.
import { createHash } from 'node:crypto';
import {
  chmodSync,
  existsSync,
  mkdirSync,
  readdirSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from 'node:fs';
import { dirname, join, basename } from 'node:path';
import { fileURLToPath } from 'node:url';
import { inflateRawSync } from 'node:zlib';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'resources', 'bin');

const argv = process.argv.slice(2);
const flagValue = (name) => {
  const i = argv.indexOf(name);
  return i >= 0 ? argv[i + 1] : null;
};
const target = flagValue('--target') || process.platform;
const checkOnly = argv.includes('--check');
const skipDeno = argv.includes('--skip-deno');

// A real binary is never this small. An HTML error page saved under an .exe
// name, or a truncated download, is, and that is what this catches.
const MIN_BINARY_BYTES = 512 * 1024;

function sha256(buffer) {
  return createHash('sha256').update(buffer).digest('hex');
}

// "<hash>  <file name>" lines, which is what yt-dlp/FFmpeg-Builds and BtbN
// publish in checksums.sha256.
function digestFromSumFile(text, assetName) {
  for (const line of String(text || '').split(/\r?\n/)) {
    const match = /^([a-fA-F0-9]{64})\s+\*?(.+)$/.exec(line.trim());
    if (match && basename(match[2].trim()) === assetName) return match[1].toLowerCase();
  }
  return null;
}

// deno publishes the Windows certutil format: "Hash      : A450F28D...".
function digestFromCertutil(text) {
  const match = /([a-fA-F0-9]{64})/.exec(String(text || ''));
  return match ? match[1].toLowerCase() : null;
}

// The checksum file that belongs to a download URL, when the release has one.
// A missing or unreachable file is a warning, not a failure: the download still
// gets the size check below.
async function publishedDigest(url, assetName, format) {
  const sumUrl =
    format === 'certutil' ? `${url}.sha256sum` : url.replace(/\/[^/]+$/, '/checksums.sha256');
  try {
    const response = await request(sumUrl, {}, 2);
    const text = await response.text();
    const digest = format === 'certutil' ? digestFromCertutil(text) : digestFromSumFile(text, assetName);
    if (!digest) {
      console.warn(`::warning::no checksum for ${assetName} in ${sumUrl}`);
      return null;
    }
    return { digest, sumUrl };
  } catch (error) {
    console.warn(`::warning::checksum unavailable for ${assetName} (${error.message})`);
    return null;
  }
}

function verifyDigest(buffer, published, step, label) {
  const actual = sha256(buffer);
  if (!published) {
    console.warn(`::warning::${label} has no published checksum; size ${buffer.length} bytes`);
    return actual;
  }
  if (published.digest !== actual) {
    fail(step, `checksum mismatch for ${label}: expected ${published.digest}, got ${actual}`, published.sumUrl);
  }
  console.log(`  checksum ok (${label})`);
  return actual;
}

function fail(step, message, extra) {
  const lines = [`::error::${step}: ${message}`];
  if (extra) lines.push(`  ${extra}`);
  console.error(lines.join('\n'));
  process.exit(1);
}

// ---------------------------------------------------------------- fetching --

const REQUEST_TIMEOUT_MS = 120_000;

async function request(url, options = {}, attempts = 3) {
  let lastError = null;
  for (let attempt = 1; attempt <= attempts; attempt += 1) {
    try {
      const response = await fetch(url, {
        redirect: 'follow',
        ...options,
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
      if (response.ok) return response;
      const body = await response.text().catch(() => '');
      lastError = new Error(
        `HTTP ${response.status} ${response.statusText}${body ? ` :: ${body.slice(0, 300)}` : ''}`
      );
      // 4xx other than rate limiting will not fix themselves.
      if (response.status >= 400 && response.status < 500 && response.status !== 429) throw lastError;
    } catch (error) {
      lastError = error;
      if (attempt === attempts) throw error;
    }
    await new Promise((resolve) => setTimeout(resolve, 1500 * attempt));
  }
  throw lastError;
}

async function download(url, step) {
  try {
    const response = await request(url);
    const buffer = Buffer.from(await response.arrayBuffer());
    if (!buffer.length) throw new Error('empty response');
    return buffer;
  } catch (error) {
    fail(step, `could not download ${url}`, error.message);
  }
}

// --------------------------------------------------------------- zip reader --
// Minimal zip extractor (stored + deflate). The archives here are plain zips,
// and doing this in Node means the build needs no unzip binary and no
// PowerShell on the Windows runner.

function extractFromZip(buffer, wantedNames, destDir) {
  const eocdSignature = 0x06054b50;
  let eocd = -1;
  for (let i = buffer.length - 22; i >= Math.max(0, buffer.length - 65_557); i -= 1) {
    if (buffer.readUInt32LE(i) === eocdSignature) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('not a zip archive (no end-of-central-directory record)');

  const entryCount = buffer.readUInt16LE(eocd + 10);
  let offset = buffer.readUInt32LE(eocd + 16);
  const wanted = wantedNames.map((n) => n.toLowerCase());
  const written = [];

  for (let i = 0; i < entryCount; i += 1) {
    if (buffer.readUInt32LE(offset) !== 0x02014b50) break;
    const method = buffer.readUInt16LE(offset + 10);
    const compressedSize = buffer.readUInt32LE(offset + 20);
    const nameLength = buffer.readUInt16LE(offset + 28);
    const extraLength = buffer.readUInt16LE(offset + 30);
    const commentLength = buffer.readUInt16LE(offset + 32);
    const localOffset = buffer.readUInt32LE(offset + 42);
    const name = buffer.toString('utf8', offset + 46, offset + 46 + nameLength);
    const entry = basename(name).toLowerCase();

    if (wanted.includes(entry)) {
      const localNameLength = buffer.readUInt16LE(localOffset + 26);
      const localExtraLength = buffer.readUInt16LE(localOffset + 28);
      const dataStart = localOffset + 30 + localNameLength + localExtraLength;
      const raw = buffer.subarray(dataStart, dataStart + compressedSize);
      const data = method === 0 ? raw : inflateRawSync(raw);
      const outPath = join(destDir, basename(name));
      writeFileSync(outPath, data);
      written.push({ name: basename(name), size: data.length });
    }

    offset += 46 + nameLength + extraLength + commentLength;
  }

  const missing = wantedNames.filter((n) => !written.some((w) => w.name.toLowerCase() === n.toLowerCase()));
  if (missing.length) throw new Error(`archive did not contain: ${missing.join(', ')}`);
  return written;
}

// ------------------------------------------------------------------- plan ----

const YTDLP_LATEST = 'https://github.com/yt-dlp/yt-dlp/releases/latest/download';
const FFMPEG_YTDLP = 'https://github.com/yt-dlp/FFmpeg-Builds/releases/latest/download';
const FFMPEG_BTBN = 'https://github.com/BtbN/FFmpeg-Builds/releases/download/latest';
const DENO_LATEST = 'https://github.com/denoland/deno/releases/latest/download';

const plan = {
  win32: {
    ytdlp: { asset: 'yt-dlp.exe', url: `${YTDLP_LATEST}/yt-dlp.exe`, name: 'yt-dlp.exe' },
    ffmpeg: {
      urls: [
        `${FFMPEG_YTDLP}/ffmpeg-master-latest-win64-gpl.zip`,
        `${FFMPEG_BTBN}/ffmpeg-master-latest-win64-gpl.zip`,
      ],
      wanted: ['ffmpeg.exe', 'ffprobe.exe'],
    },
    deno: { urls: [`${DENO_LATEST}/deno-x86_64-pc-windows-msvc.zip`], name: 'deno.exe' },
  },
  darwin: {
    ytdlp: { asset: 'yt-dlp_macos', url: `${YTDLP_LATEST}/yt-dlp_macos`, name: 'yt-dlp' },
  },
  linux: {
    ytdlp: { asset: 'yt-dlp_linux', url: `${YTDLP_LATEST}/yt-dlp_linux`, name: 'yt-dlp' },
  },
};

const chosen = plan[target];
if (!chosen) fail('config', `unknown target "${target}"`, 'use win32, darwin or linux');

// ------------------------------------------------------------------ yt-dlp ---
// The GitHub API is the one source that agrees with itself: it returns each
// asset's own sha256 digest, so the binary and the hash cannot come from two
// different builds the way the release's SHA2-256SUMS file sometimes does. The
// API is optional: a rate limit only costs us the checksum.

async function ytdlpDigest(assetName) {
  try {
    const response = await request(
      'https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest',
      { headers: { 'user-agent': 'safi-build', accept: 'application/vnd.github+json' } },
      2
    );
    const json = await response.json();
    const asset = (json.assets || []).find((a) => a.name === assetName);
    if (!asset) return null;
    return { digest: String(asset.digest || '').replace(/^sha256:/, '').toLowerCase(), tag: json.tag_name };
  } catch (error) {
    console.warn(`::warning::GitHub API unavailable for the checksum (${error.message}); downloading without it`);
    return null;
  }
}

async function main() {
  console.log(`target=${target} platform=${process.platform} node=${process.version}`);
  console.log(`cwd=${process.cwd()} out=${outDir}`);

  if (checkOnly) {
    const urls = [chosen.ytdlp.url, ...(chosen.ffmpeg?.urls || []), ...(chosen.deno?.urls || [])];
    for (const url of urls) {
      try {
        const response = await request(url, { method: 'HEAD' }, 1);
        console.log(`ok   ${response.status}  ${url}`);
      } catch (error) {
        console.log(`FAIL        ${url} :: ${error.message}`);
      }
    }
    return;
  }

  // Running this from the wrong folder would silently write the binaries
  // somewhere the packaging step never looks, so check before doing any work.
  if (!existsSync(join(root, 'package.json'))) {
    fail('setup', `no package.json in ${root}`, 'run this from the desktop project folder');
  }

  mkdirSync(outDir, { recursive: true });

  const known = await ytdlpDigest(chosen.ytdlp.asset);
  console.log(`yt-dlp: ${chosen.ytdlp.url}${known?.tag ? ` (${known.tag})` : ''}`);
  const ytdlpBytes = await download(chosen.ytdlp.url, 'yt-dlp');
  if (ytdlpBytes.length < MIN_BINARY_BYTES) {
    fail('yt-dlp', `${chosen.ytdlp.name} is only ${ytdlpBytes.length} bytes`, chosen.ytdlp.url);
  }
  const actual = sha256(ytdlpBytes);
  if (known?.digest) {
    if (known.digest !== actual) {
      fail('yt-dlp', `checksum mismatch: expected ${known.digest}, got ${actual}`, chosen.ytdlp.url);
    }
    console.log('  checksum ok (GitHub asset digest)');
  } else {
    console.warn('::warning::yt-dlp downloaded without a checksum (GitHub API rate limited)');
  }
  const ytdlpPath = join(outDir, chosen.ytdlp.name);
  writeFileSync(ytdlpPath, ytdlpBytes);
  if (process.platform !== 'win32') chmodSync(ytdlpPath, 0o755);
  console.log(`  -> ${ytdlpPath} (${(ytdlpBytes.length / 1024 / 1024).toFixed(1)} MB)`);

  // ---- ffmpeg -----------------------------------------------------------
  if (chosen.ffmpeg) {
    let extracted = null;
    let lastError = null;
    for (const url of chosen.ffmpeg.urls) {
      try {
        console.log(`ffmpeg: ${url}`);
        const zip = await download(url, 'ffmpeg');
        const published = await publishedDigest(url, basename(url), 'sumfile');
        verifyDigest(zip, published, 'ffmpeg', basename(url));
        // Unpack beside the target, check every file, and only then move them
        // into resources/bin, so a bad archive never leaves a half-written
        // binary where the packaging step looks.
        const staging = join(root, 'resources', '.incoming');
        rmSync(staging, { recursive: true, force: true });
        mkdirSync(staging, { recursive: true });
        extracted = extractFromZip(zip, chosen.ffmpeg.wanted, staging);
        for (const file of extracted) {
          if (file.size < MIN_BINARY_BYTES) {
            throw new Error(`${file.name} is only ${file.size} bytes`);
          }
          renameSync(join(staging, file.name), join(outDir, file.name));
        }
        rmSync(staging, { recursive: true, force: true });
        break;
      } catch (error) {
        lastError = error;
        console.warn(`  ! ${url} did not work (${error.message}); trying the next source`);
      }
    }
    if (!extracted) {
      fail('ffmpeg', 'no source produced ffmpeg', lastError?.message);
    }
    for (const file of extracted) console.log(`  -> ${join(outDir, file.name)} (${(file.size / 1024 / 1024).toFixed(1)} MB)`);
  } else {
    console.log('ffmpeg: skipped for this platform (the app uses ffmpeg from PATH)');
  }

  // ---- deno: what makes YouTube work with nothing installed --------------
  if (chosen.deno && !skipDeno) {
    let done = false;
    for (const url of chosen.deno.urls) {
      try {
        console.log(`deno: ${url}`);
        const zip = await download(url, 'deno');
        const published = await publishedDigest(url, basename(url), 'certutil');
        verifyDigest(zip, published, 'deno', basename(url));
        const staging = join(root, 'resources', '.incoming');
        rmSync(staging, { recursive: true, force: true });
        mkdirSync(staging, { recursive: true });
        const [file] = extractFromZip(zip, [chosen.deno.name], staging);
        if (file.size < MIN_BINARY_BYTES) throw new Error(`${file.name} is only ${file.size} bytes`);
        renameSync(join(staging, file.name), join(outDir, file.name));
        rmSync(staging, { recursive: true, force: true });
        console.log(`  -> ${join(outDir, file.name)} (${(file.size / 1024 / 1024).toFixed(1)} MB)`);
        done = true;
        break;
      } catch (error) {
        console.warn(`  ! ${url} did not work (${error.message})`);
      }
    }
    if (!done) {
      console.warn(
        '::warning::deno was not bundled; the app still builds, but YouTube will need a JavaScript runtime on the machine'
      );
    }
  }

  const listing = readdirSync(outDir).filter((f) => !f.startsWith('.'));
  console.log(`\nresources/bin: ${listing.join(', ') || '(empty)'}`);
  const expected = [chosen.ytdlp.name];
  if (chosen.ffmpeg) expected.push(...chosen.ffmpeg.wanted);
  if (chosen.deno && !skipDeno) expected.push(chosen.deno.name);
  for (const name of expected) {
    const file = join(outDir, name);
    if (!existsSync(file)) fail('verify', `${name} is missing after the run`);
    const size = statSync(file).size;
    if (size < MIN_BINARY_BYTES) fail('verify', `${name} is only ${size} bytes after the run`);
    console.log(`verified ${name} (${(size / 1024 / 1024).toFixed(1)} MB)`);
  }
  console.log('done');
}

main().catch((error) => fail('unexpected', error.message, error.stack?.split('\n')[1]));
