import { formatBytes, formatEta, formatSpeed } from '../lib/format.js'
import { ClockIcon, FolderIcon, XIcon } from './Icons.jsx'

function StatusPill({ item }) {
  const base = 'rounded-md px-1.5 py-0.5 text-[9.5px] font-bold'
  if (item.phase === 'done') return <span className={`${base} bg-mint-400/15 text-mint-400`}>تم</span>
  if (item.phase === 'error') return <span className={`${base} bg-rose-400/15 text-rose-300`}>فشل</span>
  if (item.phase === 'cancelled') return <span className={`${base} bg-white/10 text-mist-300`}>ملغي</span>
  return <span className={`${base} bg-brand-500/20 text-brand-400`}>تنزيل</span>
}

function Row({ item, onCancel, onOpenFolder }) {
  const active = item.phase === 'downloading' || item.phase === 'processing'
  const percent = Math.max(0, Math.min(100, item.percent ?? 0))
  return (
    <div className="flex gap-3 rounded-xl border border-white/[0.07] bg-ink-800/90 p-3 backdrop-blur">
      <div className="h-12 w-[84px] shrink-0 overflow-hidden rounded-lg border border-white/10 bg-ink-700">
        {item.thumb ? <img src={item.thumb} alt="" className="h-full w-full object-cover" /> : null}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex items-center gap-2">
          <h3 className="line-clamp-1 flex-1 text-[12.5px] font-bold text-white">{item.title}</h3>
          <StatusPill item={item} />
        </div>
        <div className="mt-1 flex items-center gap-2 text-[10.5px] text-mist-400">
          <span dir="ltr">{item.label}</span>
          {item.total ? <span dir="ltr">· {formatBytes(item.total)}</span> : null}
          {active && item.speed ? <span dir="ltr">· {formatSpeed(item.speed)}</span> : null}
          {active && item.eta ? <span dir="ltr">· {formatEta(item.eta)}</span> : null}
          {item.phase === 'error' && item.message ? <span className="text-rose-300">· {item.message}</span> : null}
        </div>
        <div className="mt-1.5 h-1.5 w-full overflow-hidden rounded-full bg-ink-700">
          <div
            className={`h-full rounded-full transition-[width] duration-200 ${
              item.phase === 'done' ? 'bg-mint-400' : item.phase === 'error' ? 'bg-rose-400' : 'bg-brand-500'
            }`}
            style={{ width: `${item.phase === 'done' ? 100 : Math.max(2, percent)}%` }}
          />
        </div>
      </div>
      <div className="flex shrink-0 items-center gap-1">
        {active ? (
          <button
            type="button"
            onClick={() => onCancel(item)}
            className="rounded-lg border border-white/10 p-1.5 text-mist-300 transition hover:border-rose-400/40 hover:text-rose-300"
            title="إلغاء"
          >
            <XIcon className="h-3.5 w-3.5" />
          </button>
        ) : (
          <button
            type="button"
            onClick={() => onOpenFolder(item)}
            className="rounded-lg border border-white/10 p-1.5 text-mist-300 transition hover:text-white"
            title="فتح المجلد"
          >
            <FolderIcon className="h-3.5 w-3.5" />
          </button>
        )}
      </div>
    </div>
  )
}

export default function DownloadsView({ items, onCancel, onOpenFolder }) {
  if (!items.length) {
    return (
      <div className="grid place-items-center rounded-2xl border border-dashed border-white/[0.09] bg-white/[0.015] px-6 py-16 text-center">
        <div className="mb-3 grid h-11 w-11 place-items-center rounded-xl border border-white/10 bg-ink-800 text-brand-500">
          <ClockIcon className="h-5 w-5" />
        </div>
        <p className="text-[13px] font-bold text-mist-200">مفيش تنزيلات لسه</p>
        <p className="mt-1 max-w-xs text-[11.5px] leading-relaxed text-mist-400">
          الصق رابط في الرئيسية، اختار الجودة، وهتلاقيه هنا مع التقدم والحالة.
        </p>
      </div>
    )
  }

  return (
    <div className="mx-auto w-full max-w-3xl space-y-2">
      <div className="flex items-center justify-between px-1">
        <h2 className="text-[12px] font-bold uppercase tracking-[0.14em] text-mist-400">الجلسة الحالية</h2>
        <span className="text-[10.5px] text-mist-400">عناصر: {items.length}</span>
      </div>
      {items.map((item) => (
        <Row key={item.id} item={item} onCancel={onCancel} onOpenFolder={onOpenFolder} />
      ))}
      <p className="px-1 pt-2 text-[10.5px] leading-relaxed text-mist-400">
        الملفات بتتحفظ في المجلد اللي اختارته. مفيش أي حاجة بتترفع لأي سيرفر.
      </p>
    </div>
  )
}
