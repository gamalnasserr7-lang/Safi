import { CheckIcon, DownloadIcon, LinkIcon } from './Icons.jsx'

const CARDS = [
  {
    icon: <LinkIcon className="h-4 w-4" />,
    title: 'الصق أي رابط',
    body: 'يوتيوب، فيسبوك، تيك توك، إنستجرام، X، فيميو، وحوالي ألف موقع تاني.',
  },
  {
    icon: <CheckIcon className="h-4 w-4" />,
    title: 'اختار الجودة',
    body: 'كل الجودات اللي الموقع بيقدمها فعلًا، وحجم كل واحدة قدامك قبل ما تبدأ.',
  },
  {
    icon: <DownloadIcon className="h-4 w-4" />,
    title: 'احتفظ بالملف',
    body: 'الفيديو بيتجمّع MP4، والصوت بيتحوّل MP3 أو M4A، وبيتحفظ في مجلدك.',
  },
]

export default function QuickCards() {
  return (
    <div className="grid grid-cols-3 gap-2.5">
      {CARDS.map((card) => (
        <div key={card.title} className="rounded-xl border border-white/[0.07] bg-ink-800/70 p-3.5 backdrop-blur">
          <div className="mb-2 grid h-7 w-7 place-items-center rounded-lg bg-brand-500/[0.14] text-brand-500 ring-1 ring-brand-500/25">
            {card.icon}
          </div>
          <h3 className="text-[12.5px] font-bold text-mist-200">{card.title}</h3>
          <p className="mt-1 text-[11px] leading-relaxed text-mist-400">{card.body}</p>
        </div>
      ))}
    </div>
  )
}
