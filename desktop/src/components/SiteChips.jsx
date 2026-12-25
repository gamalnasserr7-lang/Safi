const SITES = [
  { name: 'YouTube', color: '#ff2d2d' },
  { name: 'Facebook', color: '#1877f2' },
  { name: 'TikTok', color: '#16181a' },
  { name: 'Instagram', color: '#e1306c' },
  { name: 'X', color: '#16181a' },
  { name: 'Vimeo', color: '#66c7ff' },
  { name: 'SoundCloud', color: '#ff9a4d' },
  { name: 'Twitch', color: '#a970ff' },
]

export default function SiteChips() {
  return (
    <div className="flex flex-wrap items-center gap-2">
      {SITES.map((site) => (
        <span
          key={site.name}
          className="flex items-center gap-1.5 rounded-full border border-white/[0.07] bg-white/[0.03] px-2.5 py-1 text-[10.5px] text-mist-300"
        >
          <span className="h-1.5 w-1.5 rounded-full" style={{ backgroundColor: site.color }} />
          {site.name}
        </span>
      ))}
      <span className="rounded-full border border-white/[0.07] bg-white/[0.03] px-2.5 py-1 text-[10.5px] text-mist-400">
        +1000 موقع
      </span>
    </div>
  )
}
