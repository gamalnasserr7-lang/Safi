import { CheckIcon, LogoMark } from './Icons.jsx'

export default function AboutDialog({ open, onClose, status }) {
  if (!open) return null
  return (
    <div
      className="fixed inset-0 z-50 grid place-items-center bg-black/60 px-4 backdrop-blur-sm"
      onClick={onClose}
      role="presentation"
    >
      <div
        className="w-full max-w-sm rounded-2xl border border-white/[0.1] bg-ink-850 p-5 shadow-2xl"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex items-center gap-3">
          <LogoMark className="h-10 w-10" />
          <div>
            <h2 className="text-[15px] font-bold text-white">
              صافي <span className="font-normal text-mist-400">Safi</span>
            </h2>
            <p className="text-[11px] text-mist-400">الإصدار 0.1.0</p>
          </div>
        </div>

        <ul className="mt-4 space-y-2 text-[12px] text-mist-200">
          {[
            'بدون إعلانات، وبدون تتبع، وبدون أي حساب.',
            'مفيش أي بيانات بتتبعت لأي سيرفر؛ التنزيل بيتم على جهازك.',
            'الملفات بتتحفظ في المجلد اللي بتختاره بس.',
          ].map((line) => (
            <li key={line} className="flex items-start gap-2">
              <CheckIcon className="mt-0.5 h-3.5 w-3.5 shrink-0 text-brand-500" />
              <span className="leading-relaxed">{line}</span>
            </li>
          ))}
        </ul>

        <div
          className="mt-4 space-y-1.5 rounded-xl border border-white/[0.08] bg-black/25 p-3 font-mono text-[10.5px] text-mist-400"
          dir="ltr"
        >
          {[
            { label: 'yt-dlp --version', value: status?.version ?? 'not found', ok: Boolean(status?.version) },
            { label: 'install', value: status?.distribution ?? '—', ok: Boolean(status?.distribution) },
            { label: 'ffmpeg', value: status?.ffmpeg ? 'found' : 'missing', ok: Boolean(status?.ffmpeg) },
            {
              label: 'node',
              value: status?.nodeVersion ? `${status.nodeVersion}${status.nodeOk ? '' : ' (needs 22+)'}` : 'missing',
              ok: Boolean(status?.nodeOk),
            },
          ].map((row) => (
            <div key={row.label} className="flex items-baseline justify-between gap-3">
              <span>{row.label}</span>
              <span className={row.ok ? 'text-mist-200' : 'text-amber-300'}>{row.value}</span>
            </div>
          ))}
        </div>

        <button
          type="button"
          onClick={onClose}
          className="mt-5 w-full rounded-xl border border-white/10 py-2 text-[12.5px] font-medium text-mist-200 transition hover:border-white/25 hover:text-white"
        >
          إغلاق
        </button>
      </div>
    </div>
  )
}
