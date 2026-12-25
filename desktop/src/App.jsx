import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import SideRail from './components/SideRail.jsx'
import TopBar from './components/TopBar.jsx'
import SiteChips from './components/SiteChips.jsx'
import FormatSheet from './components/FormatSheet.jsx'
import DownloadsView from './components/DownloadsView.jsx'
import QuickCards from './components/QuickCards.jsx'
import AboutDialog from './components/AboutDialog.jsx'
import { ErrorNotice, FfmpegNotice, PasteHero, SetupNotice } from './components/Notices.jsx'
import { buildAudioOptions, buildVideoOptions, defaultVideoHeight } from './lib/qualities.js'

const api = typeof window !== 'undefined' ? window.studio : undefined

let itemCounter = 0
const nextItemId = () => `item-${++itemCounter}`

export default function App() {
  const [status, setStatus] = useState(null)
  const [checking, setChecking] = useState(Boolean(api))
  const [view, setView] = useState('home')
  const [url, setUrl] = useState('')
  const [probing, setProbing] = useState(false)
  const [info, setInfo] = useState(null)
  const [error, setError] = useState(null)
  const [selection, setSelection] = useState({ kind: 'video', id: 'best' })
  const [folder, setFolder] = useState('')
  const [items, setItems] = useState([])
  const [aboutOpen, setAboutOpen] = useState(false)
  const inputRef = useRef(null)

  const videoOptions = useMemo(() => buildVideoOptions(info), [info])
  const audioOptions = useMemo(() => buildAudioOptions(info), [info])

  const patchItem = useCallback((jobId, patch) => {
    setItems((prev) =>
      prev.map((item) => {
        const matches = item.jobId ? item.jobId === jobId : item.phase === 'downloading' && !item.jobId
        if (!matches) return item
        return { ...item, ...(typeof patch === 'function' ? patch(item) : patch) }
      })
    )
  }, [])

  const refreshStatus = useCallback(async (force = false) => {
    if (!api) return
    setChecking(true)
    try {
      const next = await api.status(force)
      setStatus(next)
      setFolder((current) => current || next.defaultFolder || '')
    } finally {
      setChecking(false)
    }
  }, [])

  useEffect(() => {
    refreshStatus(true)
  }, [refreshStatus])

  useEffect(() => {
    if (!api) return undefined
    const offProgress = api.onProgress((p) =>
      patchItem(p.jobId, (item) => ({
        jobId: p.jobId,
        percent: p.percent ?? item.percent ?? 0,
        downloaded: p.downloaded,
        total: p.total,
        speed: p.speed,
        eta: p.eta,
        phase: p.status === 'finished' ? 'processing' : 'downloading',
        stage: p.status === 'downloading' ? 'Downloading' : item.stage,
      }))
    )
    const offStage = api.onStage(({ jobId, stage }) => patchItem(jobId, { stage, phase: 'processing' }))
    const offLog = api.onLog(({ jobId, line }) =>
      patchItem(jobId, (item) => ({ log: [...(item.log || []), line].slice(-30) }))
    )
    const offDone = api.onDone((p) =>
      patchItem(p.jobId, (item) => ({
        phase: p.ok ? 'done' : p.cancelled ? 'cancelled' : 'error',
        percent: p.ok ? 100 : item.percent,
        files: p.files,
        folder: p.folder,
        message: p.message,
      }))
    )
    return () => {
      offProgress()
      offStage()
      offLog()
      offDone()
    }
  }, [patchItem])

  const fetchInfo = async () => {
    if (!api || probing) return
    const trimmed = url.trim()
    if (!trimmed) return
    setProbing(true)
    setError(null)
    setInfo(null)
    try {
      const result = await api.probe(trimmed)
      if (result.ok) {
        setInfo(result.info)
        setSelection({ kind: 'video', id: defaultVideoHeight(buildVideoOptions(result.info)) })
      } else {
        const titles = { YTDLP_MISSING: 'yt-dlp غير مثبّت', BLOCKED_SOURCE: 'المصدر غير مدعوم' }
        setError({
          title: titles[result.code] || 'مش قادر أقرا الرابط ده',
          message: result.message,
          raw: result.raw,
          code: result.code,
        })
      }
    } catch (e) {
      setError({ title: 'مش قادر أقرا الرابط ده', message: e.message })
    } finally {
      setProbing(false)
    }
  }

  const paste = async () => {
    try {
      const text = await navigator.clipboard.readText()
      if (text) setUrl(text.trim())
    } catch {
      inputRef.current?.focus()
    }
  }

  const chooseFolder = async () => {
    if (!api) return
    const result = await api.chooseFolder(folder)
    if (!result.canceled && result.folder) setFolder(result.folder)
  }

  const openFolder = (path) => {
    if (api && (path || folder)) api.openFolder(path || folder)
  }

  const selectedOption =
    selection.kind === 'video'
      ? videoOptions.find((o) => o.id === selection.id) || videoOptions[0]
      : audioOptions.find((o) => o.id === selection.id) || audioOptions[1]

  const startDownload = async () => {
    if (!api || !info || !selectedOption) return
    const localId = nextItemId()
    const label =
      selection.kind === 'video'
        ? `${selectedOption.label} · MP4`
        : `${selectedOption.label}${selectedOption.format ? ' · ' + selectedOption.format.toUpperCase() : ''}`
    setItems((prev) => [
      {
        id: localId,
        title: info.title,
        thumb: info.thumbnail,
        label,
        phase: 'downloading',
        percent: 0,
        stage: 'البداية…',
        log: [],
        folder,
      },
      ...prev,
    ])
    const result = await api.download({
      url: info.webpageUrl || url.trim(),
      mode: selection.kind,
      height: selection.kind === 'video' ? selection.id : undefined,
      formatId: selection.kind === 'video' ? selectedOption.formatId ?? null : null,
      audioFormat: selectedOption.format,
      audioQuality: selectedOption.quality,
      folder,
    })
    if (!result.ok) {
      setItems((prev) =>
        prev.map((item) => (item.id === localId ? { ...item, phase: 'error', message: result.message } : item))
      )
    } else {
      setItems((prev) => prev.map((item) => (item.id === localId ? { ...item, jobId: result.jobId } : item)))
    }
  }

  const cancel = (item) => {
    if (api && item.jobId) api.cancel(item.jobId)
  }

  const activeCount = items.filter((i) => i.phase === 'downloading' || i.phase === 'processing').length

  return (
    <div className="app-bg flex h-full">
      <SideRail
        view={view}
        onView={setView}
        activeCount={activeCount}
        status={status}
        checking={checking}
        onRecheck={() => refreshStatus(true)}
        onAbout={() => setAboutOpen(true)}
      />

      <div className="flex min-w-0 flex-1 flex-col">
        <TopBar
          url={url}
          onUrl={setUrl}
          onFetch={fetchInfo}
          onClear={() => {
            setUrl('')
            setInfo(null)
            setError(null)
          }}
          onPaste={paste}
          probing={probing}
          disabled={!status?.available}
        />

        <main className="flex-1 overflow-y-auto">
          <div className="mx-auto w-full max-w-[1040px] px-5 py-4">
            {view === 'home' ? (
              <div className="space-y-3.5">
                <div className="pt-2 text-center">
                  <div className="text-[34px] font-black leading-none tracking-tight text-brand-500">Safi</div>
                  <div className="mt-2 text-[12px] text-mist-400">صلي على النبي</div>
                </div>

                <SiteChips />

                {status && !status.available && !checking && <SetupNotice onRecheck={() => refreshStatus(true)} />}

                {status && status.available && !status.ffmpeg && !checking && (
                  <FfmpegNotice onRecheck={() => refreshStatus(true)} />
                )}

                {error && error.code !== 'YTDLP_MISSING' && (
                  <ErrorNotice title={error.title} message={error.message} raw={error.raw} />
                )}

                {info ? (
                  <FormatSheet
                    info={info}
                    videoOptions={videoOptions}
                    audioOptions={audioOptions}
                    selection={selection}
                    onSelect={(kind, id) => setSelection({ kind, id })}
                    folder={folder}
                    onChangeFolder={chooseFolder}
                    onOpenFolder={() => openFolder()}
                    onDownload={startDownload}
                    busy={activeCount > 0}
                  />
                ) : (
                  <PasteHero />
                )}

                <QuickCards />
              </div>
            ) : (
              <DownloadsView items={items} onCancel={cancel} onOpenFolder={(item) => openFolder(item.folder)} />
            )}
          </div>
        </main>
      </div>

      <AboutDialog open={aboutOpen} onClose={() => setAboutOpen(false)} status={status} />
    </div>
  )
}
