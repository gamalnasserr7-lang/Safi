import { AlertIcon, LinkIcon } from './Icons.jsx'

export function ErrorNotice({ title, message, raw }) {
  return (
    <div className="rounded-2xl border border-rose-400/20 bg-rose-400/[0.05] p-4">
      <div className="flex gap-3">
        <AlertIcon className="mt-0.5 h-4 w-4 shrink-0 text-rose-300" />
        <div className="min-w-0 flex-1">
          <h3 className="text-[13px] font-bold text-rose-100">{title}</h3>
          <p className="mt-1 break-words text-[12px] leading-relaxed text-rose-200/80">{message}</p>
          {raw ? (
            <details className="mt-2">
              <summary className="cursor-pointer text-[10.5px] text-rose-300/70 hover:text-rose-200">مخرجات yt-dlp</summary>
              <pre className="mt-1.5 max-h-32 overflow-auto whitespace-pre-wrap break-all rounded-lg bg-black/40 p-2 font-mono text-[10px] text-rose-200/60">
                {raw}
              </pre>
            </details>
          ) : null}
        </div>
      </div>
    </div>
  )
}

export function SetupNotice({ onRecheck }) {
  const commands = [
    { os: 'macOS', cmd: 'brew install yt-dlp' },
    { os: 'Windows', cmd: 'winget install yt-dlp' },
    { os: 'Linux', cmd: 'pipx install yt-dlp' },
  ]
  return (
    <div className="rounded-2xl border border-amber-400/20 bg-amber-400/[0.05] p-4">
      <div className="flex gap-3">
        <AlertIcon className="mt-0.5 h-4 w-4 shrink-0 text-amber-300" />
        <div className="min-w-0 flex-1">
          <h3 className="text-[13px] font-bold text-amber-100">yt-dlp غير مثبّت</h3>
          <p className="mt-1 text-[12px] leading-relaxed text-amber-200/80">
            الواجهة جاهزة، بس محتاجة yt-dlp على الجهاز عشان تقرا اللينكات وتنزّل. ثبّته وبعدها اضغط «جرّب تاني».
          </p>
          <div className="mt-2.5 grid grid-cols-3 gap-2">
            {commands.map((row) => (
              <div key={row.os} className="rounded-lg border border-white/10 bg-black/30 p-2">
                <div className="text-[10px] uppercase tracking-wide text-mist-400">{row.os}</div>
                <code className="mt-1 block break-all font-mono text-[10.5px] text-mist-200" dir="ltr">
                  {row.cmd}
                </code>
              </div>
            ))}
          </div>
          <button
            type="button"
            onClick={onRecheck}
            className="mt-3 rounded-lg border border-white/15 px-3 py-1.5 text-[11.5px] font-medium text-mist-200 transition hover:border-white/30 hover:text-white"
          >
            جرّب تاني
          </button>
        </div>
      </div>
    </div>
  )
}

export function FfmpegNotice({ onRecheck }) {
  return (
    <div className="rounded-2xl border border-amber-400/20 bg-amber-400/[0.05] p-4">
      <div className="flex gap-3">
        <AlertIcon className="mt-0.5 h-4 w-4 shrink-0 text-amber-300" />
        <div className="min-w-0 flex-1">
          <h3 className="text-[13px] font-bold text-amber-100">ffmpeg غير مثبّت</h3>
          <p className="mt-1 text-[12px] leading-relaxed text-amber-200/80">
            من غير ffmpeg، التنزيل بأعلى جودة (فيديو وصوت منفصلين بيتدمجوا) والتحويل لـMP3 مش هيشتغلوا.
            ثبّته وبعدها اضغط «جرّب تاني».
          </p>
          <div className="mt-2.5 grid grid-cols-2 gap-2">
            {[
              { os: 'Windows', cmd: 'winget install Gyan.FFmpeg' },
              { os: 'macOS', cmd: 'brew install ffmpeg' },
            ].map((row) => (
              <div key={row.os} className="rounded-lg border border-white/10 bg-black/30 p-2">
                <div className="text-[10px] uppercase tracking-wide text-mist-400">{row.os}</div>
                <code className="mt-1 block break-all font-mono text-[10.5px] text-mist-200" dir="ltr">
                  {row.cmd}
                </code>
              </div>
            ))}
          </div>
          <button
            type="button"
            onClick={onRecheck}
            className="mt-3 rounded-lg border border-white/15 px-3 py-1.5 text-[11.5px] font-medium text-mist-200 transition hover:border-white/30 hover:text-white"
          >
            جرّب تاني
          </button>
        </div>
      </div>
    </div>
  )
}

export function PasteHero() {
  return (
    <div className="rounded-2xl border border-dashed border-white/[0.1] bg-white/[0.02] px-6 py-12 text-center">
      <div className="mx-auto mb-4 grid h-12 w-12 place-items-center rounded-2xl bg-brand-500/[0.14] text-brand-500 ring-1 ring-brand-500/25">
        <LinkIcon className="h-5 w-5" />
      </div>
      <p className="text-[15px] font-bold text-white">الصق رابط للبدء</p>
      <p className="mx-auto mt-1.5 max-w-sm text-[12px] leading-relaxed text-mist-400">
        الصق الرابط في الشريط فوق، اضغط بحث، وبعدها اختار الجودة. فيديو MP4 أو صوت MP3/M4A، وفي مجلدك.
      </p>
      <div className="mt-4 flex items-center justify-center gap-4 text-[10.5px] text-mist-400">
        <span>لصق</span>
        <span className="h-1 w-1 rounded-full bg-mist-400" />
        <span>اختيار الجودة</span>
        <span className="h-1 w-1 rounded-full bg-mist-400" />
        <span>تنزيل</span>
      </div>
    </div>
  )
}
