import type { ButtonHTMLAttributes, ReactNode } from 'react'
import { ExternalLink, Loader2 } from 'lucide-react'
import { buildTxExplorerUrl } from '@/onchain-facts'
import { CHAIN_ID } from '@/lib/vicoc'
import type { StatusMeta } from '@/lib/format'
import type { TxPhase } from '@/hooks/useTx'

const TONE_STYLE: Record<StatusMeta['tone'], { bg: string; fg: string }> = {
  wait: { bg: 'rgba(16,97,166,0.10)', fg: '#0d4f89' },
  ok: { bg: 'rgba(26,128,71,0.12)', fg: 'var(--success)' },
  warn: { bg: 'rgba(161,92,7,0.12)', fg: 'var(--warn)' },
  bad: { bg: 'rgba(186,43,76,0.12)', fg: 'var(--danger)' },
  done: { bg: 'rgba(18,45,69,0.08)', fg: 'var(--ink-2)' },
}

export function StatusBadge({ meta }: { meta: StatusMeta }) {
  const tone = TONE_STYLE[meta.tone]
  return (
    <span
      className="inline-flex items-center rounded-full px-2.5 py-1 text-xs font-semibold"
      style={{ background: tone.bg, color: tone.fg }}
    >
      {meta.label}
    </span>
  )
}

interface ActionButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: 'primary' | 'ghost' | 'danger'
  loading?: boolean
  children: ReactNode
}

export function ActionButton({ variant = 'primary', loading, children, className = '', disabled, ...rest }: ActionButtonProps) {
  const style =
    variant === 'primary'
      ? { background: 'var(--accent)', color: '#fff', border: '1px solid var(--accent)' }
      : variant === 'danger'
        ? { background: 'transparent', color: 'var(--danger)', border: '1px solid rgba(186,43,76,0.35)' }
        : { background: 'var(--surface-strong)', color: 'var(--ink)', border: '1px solid var(--border)' }
  return (
    <button
      {...rest}
      disabled={disabled || loading}
      className={`flex min-h-12 w-full items-center justify-center gap-2 rounded-2xl px-4 py-3 text-sm font-semibold transition-all hover:scale-[1.01] active:scale-[0.99] disabled:cursor-not-allowed disabled:opacity-40 disabled:hover:scale-100 ${className}`}
      style={style}
    >
      {loading && <Loader2 className="size-4 animate-spin" />}
      {children}
    </button>
  )
}

/** Trạng thái giao dịch thật: chờ ví ký, chờ xác nhận, lỗi, thành công kèm link explorer. */
export function TxStatus({ phase, hash, error }: { phase: TxPhase; hash?: `0x${string}`; error: string | null }) {
  if (phase === 'idle') return null
  const url = hash ? buildTxExplorerUrl(CHAIN_ID, hash) : undefined
  return (
    <div className="inner px-4 py-3 text-xs" role="status" aria-live="polite">
      {phase === 'wallet' && <span style={{ color: 'var(--ink-2)' }}>Xác nhận trong ví của bạn...</span>}
      {phase === 'confirming' && <span style={{ color: 'var(--ink-2)' }}>Đang chờ mạng xác nhận...</span>}
      {phase === 'success' && <span style={{ color: 'var(--success)' }} className="font-semibold">Đã xác nhận trên chuỗi.</span>}
      {phase === 'error' && error && <span style={{ color: 'var(--danger)' }}>{error}</span>}
      {url && (
        <a
          href={url}
          target="_blank"
          rel="noopener noreferrer"
          className="ml-2 inline-flex items-center gap-1 font-semibold"
          style={{ color: 'var(--accent-hover)' }}
        >
          Xem giao dịch <ExternalLink className="size-3" />
        </a>
      )}
    </div>
  )
}
