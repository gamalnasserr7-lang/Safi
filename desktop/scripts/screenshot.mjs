// Development helper: launches the built app under a virtual display, optionally
// runs a snippet inside the renderer, then saves a PNG of the real window.
// Usage: xvfb-run -a node scripts/screenshot.mjs /downloads/shot.png [script.js]
import { spawn } from 'node:child_process'
import electron from 'electron'

const shot = process.argv[2] || '/tmp/studio.png'
const script = process.argv[3]

const child = spawn(electron, ['.', '--no-sandbox', '--disable-gpu', '--disable-dev-shm-usage'], {
  stdio: 'inherit',
  env: {
    ...process.env,
    STUDIO_SHOT: shot,
    STUDIO_SHOT_SCRIPT: script || '',
    STUDIO_SHOT_DELAY: process.env.STUDIO_SHOT_DELAY || '2500',
  },
})

child.on('close', (code) => process.exit(code ?? 0))
