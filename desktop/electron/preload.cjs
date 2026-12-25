'use strict';

// The renderer never touches Node or yt-dlp directly. This bridge is the only
// surface it gets, and every method is a thin call into a vetted IPC handler.
const { contextBridge, ipcRenderer } = require('electron');

function subscribe(channel, callback) {
  const listener = (_event, payload) => callback(payload);
  ipcRenderer.on(channel, listener);
  return () => ipcRenderer.removeListener(channel, listener);
}

contextBridge.exposeInMainWorld('studio', {
  status: (force = false) => ipcRenderer.invoke('studio:status', force),
  probe: (url) => ipcRenderer.invoke('studio:probe', url),
  chooseFolder: (current) => ipcRenderer.invoke('studio:choose-folder', current),
  openFolder: (folder) => ipcRenderer.invoke('studio:open-folder', folder),
  download: (request) => ipcRenderer.invoke('studio:download', request),
  cancel: (jobId) => ipcRenderer.invoke('studio:cancel', jobId),
  onProgress: (cb) => subscribe('studio:progress', cb),
  onStage: (cb) => subscribe('studio:stage', cb),
  onLog: (cb) => subscribe('studio:log', cb),
  onDone: (cb) => subscribe('studio:done', cb),
});
