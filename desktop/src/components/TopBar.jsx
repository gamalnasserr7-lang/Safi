import { PasteIcon, SearchIcon, SpinnerIcon, XIcon } from './Icons.jsx'

export default function TopBar({ url, onUrl, onFetch, onClear, onPaste, probing, disabled }) {
  const submit = (event) => {
    event.preventDefault()
    if (!probing) onFetch()
  }

  return (
    <form onSubmit={submit} className="border-b border-white/[0.06] bg-ink-950/40 px-5 py-3">
      <div className="mx-auto flex w-full max-w-[1040px] items-center gap-2 rounded-full border border-white/[0.08] bg-white/[0.04] px-2 py-1.5 focus-within:border-brand-500/60">
        <button
          type="submit"
          disabled={probing || disabled || !url.trim()}
          aria-label="بحث"
          title="بحث"
          className="grid h-9 w-9 shrink-0 place-items-center rounded-full bg-brand-500 text-ink-950 transition hover:bg-brand-400 disabled:cursor-not-allowed disabled:opacity-40"
        >
          {probing ? <SpinnerIcon className="h-4 w-4" /> : <SearchIcon className="h-4 w-4" />}
        </button>

        <input
          id="url"
          type="url"
          inputMode="url"
          spellCheck={false}
          autoComplete="off"
          value={url}
          onChange={(e) => onUrl(e.target.value)}
          placeholder="ابحث أو الصق رابط التنزيل"
          dir="ltr"
          className="h-9 min-w-0 flex-1 bg-transparent px-1 text-[13px] text-white placeholder:text-mist-400/70 focus:outline-none"
        />

        {url ? (
          <button
            type="button"
            onClick={onClear}
            aria-label="مسح"
            className="rounded-full p-1.5 text-mist-400 transition hover:bg-white/10 hover:text-white"
          >
            <XIcon className="h-3.5 w-3.5" />
          </button>
        ) : null}
        <button
          type="button"
          onClick={onPaste}
          aria-label="لصق"
          title="لصق من الحافظة"
          className="rounded-full p-1.5 text-mist-400 transition hover:bg-white/10 hover:text-white"
        >
          <PasteIcon className="h-4 w-4" />
        </button>
      </div>
    </form>
  )
}
