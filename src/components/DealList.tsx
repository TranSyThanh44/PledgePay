import type { Address } from 'viem'
import { ChevronRight, Inbox } from 'lucide-react'
import { formatUsdcAmount, shortAddress, statusMeta } from '@/lib/format'
import type { DealData } from '@/lib/vicoc'
import { StatusBadge } from '@/components/ui'

function DealCard({ deal, me, onOpen }: { deal: DealData; me: Address; onOpen: (id: bigint) => void }) {
  const isBuyer = deal.buyer.toLowerCase() === me.toLowerCase()
  const counterparty = isBuyer ? deal.seller : deal.buyer
  return (
    <button
      type="button"
      onClick={() => onOpen(deal.id)}
      className="inner flex w-full items-center gap-3 px-4 py-3.5 text-left transition-all hover:scale-[1.01] active:scale-[0.99]"
    >
      <div className="min-w-0 flex-1">
        <div className="flex items-center gap-2 text-xs" style={{ color: 'var(--subtle)' }}>
          <span className="font-semibold" style={{ color: 'var(--ink-2)' }}>#{deal.id.toString()}</span>
          <span>{isBuyer ? 'Bạn mua từ' : 'Bạn bán cho'}</span>
          <span className="mono">{shortAddress(counterparty)}</span>
        </div>
        <div className="mt-0.5 truncate text-sm font-medium" style={{ color: 'var(--ink)' }}>
          {deal.note || 'Không có ghi chú'}
        </div>
        <div className="mt-2">
          <StatusBadge meta={statusMeta(deal.status)} />
        </div>
      </div>
      <div className="text-right">
        <div className="display text-lg font-bold tabular-nums" style={{ color: 'var(--ink)' }}>
          {formatUsdcAmount(deal.amount)}
        </div>
        <div className="text-xs" style={{ color: 'var(--subtle)' }}>USDC</div>
      </div>
      <ChevronRight className="size-4 shrink-0" style={{ color: 'var(--subtle)' }} />
    </button>
  )
}

export function DealList({
  deals,
  me,
  isLoading,
  onOpen,
  onCreate,
}: {
  deals: DealData[]
  me: Address
  isLoading: boolean
  onOpen: (id: bigint) => void
  onCreate: () => void
}) {
  if (isLoading) {
    return (
      <div className="space-y-3" aria-busy="true">
        {[0, 1].map((i) => (
          <div key={i} className="inner h-24 animate-pulse" />
        ))}
      </div>
    )
  }
  if (deals.length === 0) {
    return (
      <div className="card flex flex-col items-center gap-3 px-6 py-10 text-center">
        <Inbox className="size-8" style={{ color: 'var(--subtle)' }} />
        <p className="text-sm text-pretty" style={{ color: 'var(--muted)' }}>
          Ví này chưa có giao dịch cọc nào. Tạo cọc đầu tiên rồi gửi link cho người bán.
        </p>
        <button
          type="button"
          onClick={onCreate}
          className="min-h-11 rounded-xl px-4 text-sm font-semibold"
          style={{ background: 'var(--accent)', color: '#fff' }}
        >
          Tạo cọc mới
        </button>
      </div>
    )
  }
  return (
    <div className="space-y-3">
      {deals.map((d) => (
        <DealCard key={d.id.toString()} deal={d} me={me} onOpen={onOpen} />
      ))}
    </div>
  )
}
