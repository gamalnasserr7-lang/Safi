import { ClockIcon, DownloadIcon, InfoIcon, LogoMark, SpinnerIcon } from './Icons.jsx'

function RailItem({ active, onClick, icon, label, badge }) {
  return (
    <button
      type="button"
      onClick={onClick}
      className={`relative flex w-full flex-col items-center gap-1 rounded-xl px-1 py-2.5 transition ${
        active ? 'bg-white/[0.07] text-brand-400' : 'text-mist-400 hover:bg-white/[0.04] hover:text-mist-200'
      }`}
    >
      {active && <span className="absolute right-0 top-1/2 h-6 w-[3px] -translate-y-1/2 rounded-l-full bg-brand-500" />}
      {icon}
      <span className="text-[10px] font-medium">{label}</span>
      {badge ? (
        <span className="absolute left-2 top-1.5 rounded-full bg-brand-500 px-1.5 text-[9px] font-semibold text-ink-950">
          {badge}
        </span>
      ) : null}
    </button>
  )
}

export default function SideRail({ view, onView, activeCount, status, checking, onRecheck, onAbout }) {
  return (
    <nav className="flex w-[84px] shrink-0 flex-col items-center gap-1 border-l border-white/[0.06] bg-ink-950/60 py-4">
      <div className="mb-3">
        <LogoMark className="h-9 w-9" />
      </div>

      <RailItem
        active={view === 'home'}
        onClick={() => onView('home')}
        icon={<DownloadIcon className="h-[18px] w-[18px]" />}
        label="تنزيل"
      />
      <RailItem
        active={view === 'downloads'}
        onClick={() => onView('downloads')}
        icon={<ClockIcon className="h-[18px] w-[18px]" />}
        label="المكتبة"
        badge={activeCount || null}
      />

      <div className="mt-auto flex flex-col items-center gap-1.5">
        <button
          type="button"
          onClick={onRecheck}
          title={status?.available ? `yt-dlp ${status.version}` : 'yt-dlp غير مثبّت'}
          className="grid h-8 w-8 place-items-center rounded-lg border border-white/[0.08] text-mist-400 transition hover:text-white"
        >
          {checking ? (
            <SpinnerIcon className="h-3.5 w-3.5" />
          ) : (
            <span className={`h-2 w-2 rounded-full ${status?.available ? 'bg-mint-400' : 'bg-amber-400'}`} />
          )}
        </button>
        <button
          type="button"
          onClick={onAbout}
          title="حول التطبيق"
          className="grid h-8 w-8 place-items-center rounded-lg border border-white/[0.08] text-mist-400 transition hover:text-white"
        >
          <InfoIcon className="h-3.5 w-3.5" />
        </button>
        <span className="text-[9px] uppercase tracking-wider text-mist-400/70">v0.1</span>
      </div>
    </nav>
  )
}
