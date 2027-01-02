import { prettyHeight } from './format.js'

const AUDIO_BITRATES = { 320: 320, 192: 192, 128: 128 }

function bestAudioFormat(formats) {
  const audio = formats.filter((f) => f.kind === 'audio')
  if (!audio.length) return null
  return audio.sort((a, b) => (b.abr ?? b.tbr ?? 0) - (a.abr ?? a.tbr ?? 0))[0]
}

// 'unknown' covers sites that report a stream without naming its codecs.
function videoFormats(formats) {
  return formats
    .filter((f) => f.kind === 'video' || f.kind === 'both' || f.kind === 'unknown')
    .filter((f) => Number.isFinite(f.height) && f.height > 0)
}

function bytesFor(format, duration) {
  if (!format) return null
  if (format.filesize) return format.filesize
  if (format.tbr && duration) return (format.tbr * 1000 * duration) / 8
  return null
}

function bestAtHeight(formats, height) {
  const candidates = videoFormats(formats).filter((f) => f.height <= height)
  if (!candidates.length) return null
  return candidates.sort((a, b) => b.height - a.height || (b.tbr ?? 0) - (a.tbr ?? 0))[0]
}

function describeStream(formats, height, audioFormat, duration) {
  const top = bestAtHeight(formats, height)
  if (!top) return null
  let size = bytesFor(top, duration)
  let formatId = null
  if (top.kind === 'video') {
    // Video-only stream: yt-dlp will mux the best audio alongside it.
    const audioBytes = bytesFor(audioFormat, duration)
    if (audioBytes) size = (size ?? 0) + audioBytes
  } else {
    // Already muxed (or an unnamed single stream): download exactly this one.
    formatId = top.id
  }
  return { size: size ?? null, formatId, ext: top.ext || '' }
}

export function buildVideoOptions(info) {
  const formats = info?.formats ?? []
  const duration = info?.duration ?? null
  const heights = [...new Set(videoFormats(formats).map((f) => f.height))].sort((a, b) => b - a).slice(0, 8)
  const audio = bestAudioFormat(formats)

  // Some sites report a stream without a height. The best selector still works.
  if (!heights.length) {
    return [{ id: 'best', label: 'الأفضل', sub: 'أعلى جودة متاحة', size: null, formatId: null }]
  }

  return heights.map((height) => {
    const stream = describeStream(formats, height, audio, duration)
    return {
      id: String(height),
      label: `${height}p`,
      sub: prettyHeight(height) || (stream?.ext || 'original').toUpperCase(),
      size: stream?.size ?? null,
      formatId: stream?.formatId ?? null,
    }
  })
}

export function buildAudioOptions(info) {
  const duration = info?.duration ?? null
  const pick = (kbps) => (duration ? Math.round((AUDIO_BITRATES[kbps] * 1000 * duration) / 8) : null)
  return [
    { id: 'mp3-320', format: 'mp3', quality: '320', label: 'MP3 320', sub: 'أعلى جودة', size: pick(320) },
    { id: 'mp3-192', format: 'mp3', quality: '192', label: 'MP3 192', sub: 'متوازن', size: pick(192) },
    { id: 'mp3-128', format: 'mp3', quality: '128', label: 'MP3 128', sub: 'أصغر حجم', size: pick(128) },
    { id: 'm4a-best', format: 'm4a', quality: '0', label: 'M4A', sub: 'بدون تحويل', size: null },
  ]
}

export function defaultVideoHeight(options) {
  if (!options.length) return 'best'
  const preferred = options.find((o) => o.id === '1080')
  return preferred ? preferred.id : options[0].id
}
