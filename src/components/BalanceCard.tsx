import { useAccount } from 'wagmi'
import { TokenUSDC } from '@web3icons/react'
import { Amount, usdcDecimalsFor } from '@/onchain-money'
import { CHAIN_ID } from '@/lib/vicoc'
import { useUsdcBalance } from '@/hooks/useDeals'

const HOW_IT_WORKS = [
  'Người mua gửi USDC vào cọc',
  'Người bán giao hàng',
  'Người mua bấm "Đã nhận hàng" thì tiền mới chuyển',
]

export function BalanceCard() {
  const { address, isConnected } = useAccount()
  const balance = useUsdcBalance(address)
  const shown = balance.data !== undefined ? Amount.fromRaw(balance.data, usdcDecimalsFor(CHAIN_ID)).toFixed(2) : undefined

  return (
    <section className="card p-5">
      <div className="flex items-center gap-1.5">
        <TokenUSDC variant="branded" size={18} />
        <span className="text-xs font-semibold" style={{ color: 'var(--muted)' }}>Số dư USDC của bạn (Arc Testnet)</span>
      </div>
      <div className="mt-2 flex items-baseline gap-1.5">
        <span className="display text-4xl font-bold tabular-nums" style={{ color: 'var(--ink)' }}>
          {!isConnected ? '--' : shown ?? '...'}
        </span>
        <span className="text-lg font-medium" style={{ color: 'var(--subtle)' }}>USDC</span>
      </div>
      <p className="mt-1 text-xs" style={{ color: 'var(--muted)' }}>
        {isConnected ? 'Cũng là số dư trả phí gas trên Arc.' : 'Kết nối ví để xem số dư.'}
      </p>
      <ol className="mt-4 space-y-1.5 border-t pt-4" style={{ borderColor: 'var(--border)' }}>
        {HOW_IT_WORKS.map((text, i) => (
          <li key={text} className="flex items-start gap-2.5 text-sm" style={{ color: 'var(--ink-2)' }}>
            <span
              className="mt-0.5 flex size-5 shrink-0 items-center justify-center rounded-full text-xs font-bold"
              style={{ background: 'var(--surface-muted)', color: 'var(--ink)' }}
            >
              {i + 1}
            </span>
            {text}
          </li>
        ))}
      </ol>
    </section>
  )
}
