const base = 'h-4 w-4'

function Svg({ children, className = base, fill = 'none', strokeWidth = 1.8 }) {
  return (
    <svg viewBox="0 0 24 24" fill={fill} stroke="currentColor" strokeWidth={strokeWidth}
      strokeLinecap="round" strokeLinejoin="round" className={className} aria-hidden="true">
      {children}
    </svg>
  )
}

export const DownloadIcon = ({ className }) => (
  <Svg className={className}>
    <path d="M12 3v11" /><path d="m7.5 10.5 4.5 4.5 4.5-4.5" />
    <path d="M4 17.5V19a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-1.5" />
  </Svg>
)
export const LinkIcon = ({ className }) => (
  <Svg className={className}>
    <path d="M10.5 13.5a4 4 0 0 0 5.7 0l2.6-2.6a4 4 0 0 0-5.7-5.7l-1.4 1.4" />
    <path d="M13.5 10.5a4 4 0 0 0-5.7 0l-2.6 2.6a4 4 0 0 0 5.7 5.7l1.4-1.4" />
  </Svg>
)
export const SearchIcon = ({ className }) => (
  <Svg className={className}><circle cx="11" cy="11" r="6.5" /><path d="m16 16 4 4" /></Svg>
)
export const FolderIcon = ({ className }) => (
  <Svg className={className}>
    <path d="M3 7.5A1.5 1.5 0 0 1 4.5 6h4l2 2.5h7A1.5 1.5 0 0 1 19 10v7.5A1.5 1.5 0 0 1 17.5 19h-13A1.5 1.5 0 0 1 3 17.5Z" />
  </Svg>
)
export const FilmIcon = ({ className }) => (
  <Svg className={className}><rect x="3" y="5" width="18" height="14" rx="2" /><path d="M3 9h18M3 15h18M8 5v14M16 5v14" /></Svg>
)
export const WaveIcon = ({ className }) => (
  <Svg className={className}><path d="M4 12v-1M8 12V8M12 12V5M16 12v-3M20 12v-1" /><path d="M4 15v1M8 15v3M12 15v4M16 15v3M20 15v1" opacity=".5" /></Svg>
)
export const XIcon = ({ className }) => (
  <Svg className={className}><path d="m6 6 12 12M18 6 6 18" /></Svg>
)
export const CheckIcon = ({ className }) => (
  <Svg className={className} strokeWidth={2.1}><path d="m5 12.5 4.5 4.5L19 7" /></Svg>
)
export const AlertIcon = ({ className }) => (
  <Svg className={className}><path d="M12 4.5 21 19.5H3Z" /><path d="M12 10v4M12 17h.01" /></Svg>
)
export const SpinnerIcon = ({ className = base }) => (
  <svg viewBox="0 0 24 24" fill="none" className={`animate-spin ${className}`} aria-hidden="true">
    <circle cx="12" cy="12" r="8.5" stroke="currentColor" strokeOpacity=".22" strokeWidth="2.5" />
    <path d="M20.5 12a8.5 8.5 0 0 0-8.5-8.5" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" />
  </svg>
)
export const LogoMark = ({ className = 'h-9 w-9' }) => (
  <div className={`${className} grid place-items-center rounded-xl bg-gradient-to-br from-brand-400 via-brand-500 to-indigo-600 shadow-lg shadow-brand-600/25`}>
    <DownloadIcon className="h-4.5 w-4.5 text-white" />
  </div>
)

export const HomeIcon = ({ className }) => (
  <Svg className={className}><path d="M4 10.5 12 4l8 6.5V19a1 1 0 0 1-1 1h-4.5v-6h-5v6H5a1 1 0 0 1-1-1Z" /></Svg>
)
export const PasteIcon = ({ className }) => (
  <Svg className={className}>
    <rect x="8" y="4" width="8" height="3.5" rx="1.2" />
    <path d="M16 6h2.5A1.5 1.5 0 0 1 20 7.5v11A1.5 1.5 0 0 1 18.5 20h-13A1.5 1.5 0 0 1 4 18.5v-11A1.5 1.5 0 0 1 5.5 6H8" />
  </Svg>
)
export const ArrowRightIcon = ({ className }) => (
  <Svg className={className}><path d="M5 12h14" /><path d="m13 6 6 6-6 6" /></Svg>
)
export const ClockIcon = ({ className }) => (
  <Svg className={className}><circle cx="12" cy="12" r="8.5" /><path d="M12 7.5V12l3 2" /></Svg>
)

export const InfoIcon = ({ className }) => (
  <Svg className={className}><circle cx="12" cy="12" r="8.5" /><path d="M12 11v5M12 8h.01" /></Svg>
)
