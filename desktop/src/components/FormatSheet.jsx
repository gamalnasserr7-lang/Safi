import { formatBytes, formatDuration, hostOf, shortenPath } from '../lib/format.js'
import { CheckIcon, FilmIcon, FolderIcon, SpinnerIcon, WaveIcon } from './Icons.jsx'

function Tile({ option, selected, onSelect, disabled }) {
  return (
    <button
      type="button"
      onClick={disabled ? undefined : onSelect}
      className={`relative rounded-xl border px-3 py-2.5 text-center transition ${
        selected
          ? 'border-brand-500 bg-brand-500/[0.16]'
          : 'border-white/[0.07] bg-white/[0.03] hover:border-white/20 hover:bg-white/[0.06]'
      } ${disabled ? 'cursor-not-allowed opacity-60' : ''}`}
    >
      {selected && (
        <span className="absolute bottom-1.5 left-1.5 grid h-3.5 w-3.5 place-items-center rounded-full bg-brand-500 text-ink-950">
          <CheckIcon className="h-2.5 w-2.5" />
        </span>
      )}
      <div className={`text-[13px] font-bold ${selected ? 'text-brand-400' : 'text-mist-200'}`}>{option.label}</div>
      <div className="mt-0.5 text-[10.5px] tabular-nums text-mist-400" dir="ltr">
        {option.size ? formatBytes(option.size) : option.sub || '—'}
      </div>
    </button>
  )
}

export default function FormatSheet({
  info,
  videoOptions,
  audioOptions,
  selection,
  onSelect,
  folder,
  onChangeFolder,
  onOpenFolder,
  onDownload,
  busy,
}) {
  const chosen =
    selection.kind === 'video'
      ? videoOptions.find((o) => o.id === selection.id)
      : audioOptions.find((o) => o.id === selection.id)

  return (
    <section className="overflow-hidden rounded-2xl border border-white/[0.08] bg-ink-800/90 shadow-[0_24px_60px_-30px_rgba(0,0,0,0.9)] backdrop-blur">
      <div className="flex items-center gap-3 border-b border-white/[0.06] bg-white/[0.02] px-4 py-3.5">
        <div className="h-12 w-[84px] shrink-0 overflow-hidden rounded-lg border border-white/10 bg-ink-700">
          {info.thumbnail ? <img src={info.thumbnail} alt="" className="h-full w-full object-cover" /> : null}
        </div>
        <div className="min-w-0 flex-1">
          <h2 className="line-clamp-1 text-[13.5px] font-bold text-white">{info.title}</h2>
          <p className="mt-0.5 truncate text-[11px] text-mist-400">
            {[formatDuration(info.duration), info.extractor, hostOf(info.webpageUrl)].filter(Boolean).join(' · ')}
          </p>
        </div>
        <span className="shrink-0 rounded-md border border-white/[0.08] px-2 py-1 text-[10px] text-mist-400">
          {info.formats.length} صيغة
        </span>
      </div>

      <div className="space-y-4 px-4 py-4">
        <div>
          <div className="mb-2 flex items-center gap-1.5">
            <WaveIcon className="h-3.5 w-3.5 text-mist-400" />
            <h3 className="text-[11px] font-bold uppercase tracking-[0.14em] text-mist-300">صوت</h3>
          </div>
          <div className="grid grid-cols-4 gap-2">
            {audioOptions.map((option) => (
              <Tile
                key={option.id}
                option={option}
                selected={selection.kind === 'audio' && selection.id === option.id}
                onSelect={() => onSelect('audio', option.id)}
                disabled={busy}
              />
            ))}
          </div>
        </div>

        <div>
          <div className="mb-2 flex items-center gap-1.5">
            <FilmIcon className="h-3.5 w-3.5 text-mist-400" />
            <h3 className="text-[11px] font-bold uppercase tracking-[0.14em] text-mist-300">فيديو · MP4</h3>
          </div>
          {videoOptions.length ? (
            <div className="grid grid-cols-4 gap-2">
              {videoOptions.map((option) => (
                <Tile
                  key={option.id}
                  option={option}
                  selected={selection.kind === 'video' && selection.id === option.id}
                  onSelect={() => onSelect('video', option.id)}
                  disabled={busy}
                />
              ))}
            </div>
          ) : (
            <p className="rounded-xl border border-white/[0.06] bg-white/[0.02] px-3 py-3 text-[11.5px] text-mist-400">
              الرابط ده مافيهوش فيديو. الصوت شغال عادي.
            </p>
          )}
        </div>
      </div>

      <div className="flex items-center gap-3 border-t border-white/[0.06] bg-white/[0.02] px-4 py-3">
        <button
          type="button"
          onClick={onChangeFolder}
          className="flex min-w-0 items-center gap-2 rounded-lg border border-white/[0.08] px-2.5 py-2 text-left transition hover:border-white/20"
          title={folder}
        >
          <FolderIcon className="h-4 w-4 shrink-0 text-brand-500" />
          <span className="truncate font-mono text-[10.5px] text-mist-300">{shortenPath(folder, 28) || 'اختار مجلد'}</span>
        </button>
        <button
          type="button"
          onClick={onOpenFolder}
          className="rounded-lg px-2 py-2 text-[10.5px] font-medium text-mist-400 transition hover:text-white"
        >
          فتح
        </button>

        <div className="mr-auto flex items-center gap-3">
          <span className="text-[11px] tabular-nums text-mist-400" dir="ltr">
            {chosen?.size ? `≈ ${formatBytes(chosen.size)}` : 'الحجم غير معروف'}
          </span>
          <button
            type="button"
            onClick={onDownload}
            disabled={busy || !chosen}
            className="flex h-10 items-center gap-2 rounded-xl bg-gradient-to-b from-brand-400 to-brand-600 px-5 text-[13px] font-bold text-ink-950 shadow-lg shadow-brand-600/20 transition hover:from-brand-400 hover:to-brand-500 disabled:cursor-not-allowed disabled:from-ink-700 disabled:to-ink-700 disabled:text-mist-400 disabled:shadow-none"
          >
            {busy ? <SpinnerIcon className="h-4 w-4" /> : <FilmIcon className="h-4 w-4" />}
            {busy ? 'بيتنزّل…' : 'تنزيل'}
          </button>
        </div>
      </div>
    </section>
  )
}
