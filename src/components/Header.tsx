import { ConnectKitButton } from 'connectkit'
import { Lock } from 'lucide-react'

export function Header() {
  return (
    <header className="flex items-center justify-between gap-3 py-4">
      <div className="flex items-center gap-2.5">
        <div className="flex size-10 items-center justify-center rounded-2xl" style={{ background: 'var(--accent)' }}>
          <Lock className="size-5 text-white" />
        </div>
        <div>
          <h1 className="display text-xl font-bold leading-tight" style={{ color: 'var(--ink)' }}>PledgePay</h1>
          <p className="text-xs" style={{ color: 'var(--muted)' }}>Escrow USDC cho mua bán nhỏ</p>
        </div>
      </div>
      <ConnectKitButton.Custom>
        {({ isConnected, show, truncatedAddress }) => (
          <button
            type="button"
            onClick={show}
            className="mono min-h-11 rounded-full px-4 text-xs font-semibold transition-all hover:scale-[1.02] active:scale-[0.98]"
            style={
              isConnected
                ? { background: 'var(--surface-strong)', color: 'var(--ink)', border: '1px solid var(--border)' }
                : { background: 'var(--accent)', color: '#fff', border: '1px solid var(--accent)' }
            }
          >
            {isConnected ? truncatedAddress : 'Kết nối ví'}
          </button>
        )}
      </ConnectKitButton.Custom>
    </header>
  )
}
