'use strict';

const { app, BrowserWindow, dialog, ipcMain, shell } = require('electron');
const path = require('node:path');
const fs = require('node:fs');
const { spawn } = require('node:child_process');
const ytdlp = require('./ytdlp.cjs');
const urlValidator = require('./url-validator.cjs');
const blocked = require('./blocked-sources.cjs');

app.setName('Safi');

// Packaged builds carry yt-dlp, ffmpeg and deno in resources/bin; running from
// source uses the same folder in the project. ytdlp.cjs prefers them over PATH.
ytdlp.setBundledDir(
  app.isPackaged ? path.join(process.resourcesPath, 'bin') : path.join(__dirname, '..', 'resources', 'bin')
);

const DEV_URL = process.env.VITE_DEV_SERVER_URL;
const isDev = Boolean(DEV_URL);

/** @type {BrowserWindow | null} */
let mainWindow = null;

// jobId -> { child, cancelled }
const jobs = new Map();

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1180,
    height: 760,
    minWidth: 960,
    minHeight: 660,
    show: false,
    backgroundColor: '#070a10',
    title: 'Safi',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.cjs'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      webSecurity: true,
      // The window shows the app and nothing else: no <webview>, no mixed
      // content, and dropping a link on it does not navigate.
      webviewTag: false,
      allowRunningInsecureContent: false,
      navigateOnDragDrop: false,
      spellcheck: false,
    },
  });

  mainWindow.once('ready-to-show', () => mainWindow.show());

  guardNavigation(mainWindow.webContents);

  if (isDev) {
    mainWindow.loadURL(DEV_URL);
  } else {
    mainWindow.loadFile(path.join(__dirname, '..', 'dist', 'index.html'));
  }

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

// Keeps a window inside the app.
//
// Every route out of the window is closed here: new windows are denied, in-page
// navigation and redirects are cancelled, a <webview> cannot be attached, and no
// permission (camera, mic, notifications, clipboard) is ever granted. Anything
// that is a real http(s) link goes to the system browser instead.
function guardNavigation(webContents) {
  const isAppUrl = (url) => (isDev ? String(url).startsWith(DEV_URL) : String(url).startsWith('file://'));

  webContents.setWindowOpenHandler(({ url }) => {
    if (/^https?:\/\//i.test(url)) shell.openExternal(url);
    return { action: 'deny' };
  });

  const keepInside = (event, url) => {
    if (isAppUrl(url)) return;
    event.preventDefault();
    if (/^https?:\/\//i.test(url)) shell.openExternal(url);
  };

  webContents.on('will-navigate', keepInside);
  webContents.on('will-redirect', keepInside);
  webContents.on('will-attach-webview', (event) => event.preventDefault());

  const session = webContents.session;
  if (session) {
    session.setPermissionRequestHandler((_wc, _permission, callback) => callback(false));
    session.setPermissionCheckHandler(() => false);
  }
}

function send(channel, payload) {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send(channel, payload);
  }
}

function defaultDownloadFolder() {
  try {
    return app.getPath('downloads');
  } catch {
    return app.getPath('home');
  }
}

// ---------------------------------------------------------------- probe ----

ipcMain.handle('studio:status', async (_event, force) => {
  const status = ytdlp.toolchainStatus(Boolean(force));
  return { ...status, defaultFolder: defaultDownloadFolder() };
});

ipcMain.handle('studio:probe', async (_event, url) => {
  const urlProblem = urlValidator.problem(url);
  if (urlProblem) {
    return { ok: false, code: 'BAD_URL', message: urlProblem, raw: '' };
  }
  const blockedDomain = blocked.blockedDomain(url);
  if (blockedDomain) {
    return {
      ok: false,
      code: 'BLOCKED_SOURCE',
      message: blocked.REFUSAL_MESSAGE,
      raw: '',
      blockedDomain,
    };
  }
  try {
    const info = await ytdlp.probe(url);
    return { ok: true, info };
  } catch (error) {
    const raw = error.raw || '';
    return {
      ok: false,
      code: error.code || 'PROBE_FAILED',
      message: ytdlp.explainError(raw || error.message) || error.message || 'Could not read that link.',
      raw,
    };
  }
});

ipcMain.handle('studio:choose-folder', async (_event, current) => {
  const result = await dialog.showOpenDialog(mainWindow, {
    title: 'Choose where downloads go',
    defaultPath: typeof current === 'string' && current ? current : defaultDownloadFolder(),
    properties: ['openDirectory', 'createDirectory'],
  });
  if (result.canceled || !result.filePaths[0]) return { canceled: true, folder: null };
  return { canceled: false, folder: result.filePaths[0] };
});

ipcMain.handle('studio:open-folder', async (_event, folder) => {
  if (typeof folder !== 'string' || !folder) return { ok: false };
  try {
    if (!fs.existsSync(folder)) return { ok: false, message: 'That folder no longer exists.' };
    await shell.openPath(folder);
    return { ok: true };
  } catch (error) {
    return { ok: false, message: error.message };
  }
});

// ------------------------------------------------------------- download ----

function parseProgress(line) {
  // __P|status|downloaded|total|total_estimate|speed|eta
  const parts = line.split('|');
  if (parts.length < 7) return null;
  const num = (v) => {
    const n = Number(v);
    return Number.isFinite(n) && n >= 0 ? n : null;
  };
  const downloaded = num(parts[2]);
  const total = num(parts[3]) ?? num(parts[4]);
  const speed = num(parts[5]);
  const eta = num(parts[6]);
  let percent = null;
  if (downloaded != null && total) percent = Math.min(100, (downloaded / total) * 100);
  return { status: parts[1], downloaded, total, speed, eta, percent };
}

function stageForLine(line) {
  if (line.startsWith('[Merger]')) return 'Merging video and audio';
  if (line.startsWith('[ExtractAudio]')) return 'Converting audio';
  if (line.startsWith('[FixupM3u8]') || line.startsWith('[FixupM4a]')) return 'Fixing container';
  if (line.startsWith('[Metadata]')) return 'Writing metadata';
  if (line.startsWith('[MoveFiles]')) return 'Finishing up';
  if (line.startsWith('[download] Destination:')) return 'Starting download';
  return null;
}

ipcMain.handle('studio:download', async (_event, request) => {
  const urlProblem = urlValidator.problem(request?.url);
  if (urlProblem) {
    return { ok: false, code: 'BAD_URL', message: urlProblem };
  }
  const blockedDomain = blocked.blockedDomain(request?.url);
  if (blockedDomain) {
    return { ok: false, message: blocked.REFUSAL_MESSAGE };
  }

  const status = ytdlp.toolchainStatus();
  if (!status.available) {
    return { ok: false, message: 'yt-dlp مش مثبّت على الجهاز (أو مش على الـPATH).' };
  }

  // MP3/M4A always goes through ffmpeg, so say it before the job starts instead
  // of letting it die in the middle of the download.
  if (request?.mode === 'audio' && !status.ffmpeg) {
    return {
      ok: false,
      message:
        'التحويل لصوت محتاج ffmpeg. ثبّته بالأمر: winget install Gyan.FFmpeg (ويندوز) أو brew install ffmpeg (ماك)، وبعدها اقفل التطبيق وافتحه تاني.',
    };
  }

  let args;
  try {
    args = ytdlp.buildDownloadArgs({
      url: request?.url,
      mode: request?.mode === 'audio' ? 'audio' : 'video',
      height: request?.height,
      formatId: request?.formatId,
      audioFormat: request?.audioFormat,
      audioQuality: request?.audioQuality,
      folder: request?.folder,
      ffmpegBin: ytdlp.resolveToolchain().ffmpeg?.bin,
      ytdlpBin: status.bin,
    });
  } catch (error) {
    return { ok: false, message: error.message };
  }

  const folder = request?.folder;
  if (typeof folder !== 'string' || !folder) {
    return { ok: false, message: 'اختار مجلد الحفظ الأول.' };
  }
  try {
    fs.mkdirSync(folder, { recursive: true });
  } catch (error) {
    return { ok: false, message: `مش قادر أكتب في المجلد ده: ${error.message}` };
  }

  const jobId = `job-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 8)}`;
  const child = spawn(status.bin, args, {
    shell: false,
    windowsHide: true,
    stdio: ['ignore', 'pipe', 'pipe'],
    cwd: folder,
  });

  jobs.set(jobId, { child, cancelled: false });

  const files = [];
  let lastEmit = 0;
  let lastProgress = null;

  const handleLine = (raw) => {
    const line = raw.trimEnd();
    if (!line) return;

    if (line.startsWith('__P|')) {
      const p = parseProgress(line.slice(4));
      if (p) {
        lastProgress = p;
        const now = Date.now();
        if (now - lastEmit > 140 || p.status !== 'downloading') {
          lastEmit = now;
          send('studio:progress', { jobId, ...p });
        }
      }
      return;
    }

    if (line.startsWith('__FILE__')) {
      const file = line.slice('__FILE__'.length).trim();
      if (file) files.push(file);
      return;
    }

    const stage = stageForLine(line);
    if (stage) send('studio:stage', { jobId, stage });

    // Keep the raw tail for the details panel; never send the whole log.
    send('studio:log', { jobId, line });
  };

  let stderrTail = '';
  let buffer = '';
  const onData = (chunk) => {
    buffer += chunk.toString();
    const lines = buffer.split('\n');
    buffer = lines.pop() ?? '';
    for (const line of lines) handleLine(line);
  };

  child.stdout.on('data', onData);
  child.stderr.on('data', (chunk) => {
    stderrTail = `${stderrTail}${chunk.toString()}`.slice(-4000);
    onData(chunk);
  });

  child.on('error', (error) => {
    jobs.delete(jobId);
    send('studio:done', { jobId, ok: false, files, message: `مش قادر أشغّل yt-dlp: ${error.message}` });
  });

  child.on('close', (code) => {
    const job = jobs.get(jobId);
    jobs.delete(jobId);
    if (job?.cancelled) {
      send('studio:done', { jobId, ok: false, cancelled: true, files, message: 'التنزيل اتلغى.' });
      return;
    }
    if (code === 0) {
      send('studio:progress', { jobId, status: 'finished', percent: 100, ...(lastProgress || {}) });
      send('studio:done', { jobId, ok: true, files, folder });
    } else {
      send('studio:done', {
        jobId,
        ok: false,
        files,
        message:
          ytdlp.explainError(stderrTail) ||
          ytdlp.cleanError(stderrTail) ||
          `yt-dlp stopped with code ${code}.`,
        raw: (stderrTail || '').trim(),
      });
    }
  });

  return { ok: true, jobId };
});

ipcMain.handle('studio:cancel', async (_event, jobId) => {
  const job = jobs.get(jobId);
  if (!job) return { ok: false };
  job.cancelled = true;
  try {
    if (process.platform === 'win32') {
      spawn('taskkill', ['/pid', String(job.child.pid), '/T', '/F'], { windowsHide: true });
    } else {
      job.child.kill('SIGTERM');
      setTimeout(() => {
        if (!job.child.killed) job.child.kill('SIGKILL');
      }, 2500);
    }
    return { ok: true };
  } catch {
    return { ok: false };
  }
});

// ----------------------------------------------------------------- app -----

app.whenReady().then(() => {
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });

  // Screenshot harness: only used by scripts/screenshot.mjs during development.
  const shotPath = process.env.STUDIO_SHOT;
  if (shotPath && mainWindow) {
    mainWindow.webContents.once('did-finish-load', async () => {
      const scriptFile = process.env.STUDIO_SHOT_SCRIPT;
      if (scriptFile && fs.existsSync(scriptFile)) {
        try {
          const result = await mainWindow.webContents.executeJavaScript(fs.readFileSync(scriptFile, 'utf8'), true);
          console.log('[screenshot] script result:', result);
        } catch (error) {
          console.error('[screenshot] script failed:', error.message);
        }
      }
      await new Promise((r) => setTimeout(r, Number(process.env.STUDIO_SHOT_DELAY || 1800)));
      const image = await mainWindow.webContents.capturePage();
      fs.writeFileSync(shotPath, image.toPNG());
      console.log(`[screenshot] saved ${shotPath}`);
      app.quit();
    });
  }
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});

app.on('before-quit', () => {
  for (const [, job] of jobs) {
    try {
      job.child.kill('SIGKILL');
    } catch {
      /* ignore */
    }
  }
});
