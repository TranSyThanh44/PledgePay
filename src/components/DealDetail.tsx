import { useEffect, useState } from 'react'
import { useAccount } from 'wagmi'
import { ArrowLeft, Check, Copy, ExternalLink, Send } from 'lucide-react'
import { toast } from 'sonner'
import { buildShareLink } from '@/lib/share'
import { buildAddressExplorerUrl } from '@/onchain-facts'
import { CHAIN_ID, Status, VICOC_ADDRESS, type DealData } from '@/lib/vicoc'
import { formatUsdcAmount, shortAddress, statusMeta } from '@/lib/format'
import { useDeal, useNow } from '@/hooks/useDeals'
import { DealActions } from '@/components/DealActions'
import { StatusBadge } from '@/components/ui'

function Steps({ status }: { status: number }) {
  const funded = status >= Status.Funded
  const shipped = status === Status.Shipped || status === Status.Completed || status === Status.Disputed || status === Status.Resolved
  const finished = status === Status.Completed || status === Status.Refunded || status === Status.Resolved
  const finalLabel =
    status === Status.Refunded ? 'Đã hoàn tiền' : status === Status.Resolved ? 'Đã giải quyết' : 'Tiền về người bán'
  const steps = [
    { label: 'Đã cọc USDC', done: funded },
    { label: 'Giao hàng', done: shipped },
    { label: finalLabel, done: finished },
  ]
  return (
    <ol className="flex items-start" aria-label="Tiến trình giao dịch">
      {steps.map((s, i) => (
        <li key={s.label} className="flex flex-1 flex-col items-center gap-1.5 text-center">
          <div className="flex w-full items-center">
            <div className="h-0.5 flex-1" style={{ background: i === 0 ? 'transparent' : s.done ? 'var(--accent)' : 'var(--border)' }} />
            <div
              className="flex size-7 items-center justify-center rounded-full text-xs font-bold"
              style={s.done ? { background: 'var(--accent)', color: '#fff' } : { background: 'var(--surface-muted)', color: 'var(--subtle)' }}
            >
              {s.done ? <Check className="size-4" /> : i + 1}
            </div>
            <div className="h-0.5 flex-1" style={{ background: i === steps.length - 1 ? 'transparent' : steps[i + 1].done ? 'var(--accent)' : 'var(--border)' }} />
          </div>
          <span className="text-xs font-medium" style={{ color: s.done ? 'var(--ink)' : 'var(--subtle)' }}>{s.label}</span>
        </li>
      ))}
    </ol>
  )
}

function Party({ role, address, isYou }: { role: string; address: string; isYou: boolean }) {
  return (
    <div className="inner flex-1 px-3 py-2.5">
      <div className="text-xs font-semibold" style={{ color: 'var(--subtle)' }}>{role}{isYou ? ' (bạn)' : ''}</div>
      <a
        href={buildAddressExplorerUrl(CHAIN_ID, address)}
        target="_blank"
        rel="noopener noreferrer"
        className="mono mt-0.5 inline-flex items-center gap-1 text-xs"
        style={{ color: 'var(--ink)' }}
      >
        {shortAddress(address)} <ExternalLink className="size-3" />
      </a>
    </div>
  )
}

function ShareBox({ deal }: { deal: DealData }) {
  const [link, setLink] = useState<string>()
  useEffect(() => {
    let cancelled = false
    void buildShareLink(`/?deal=${deal.id.toString()}`).then((l) => {
      if (!cancelled) setLink(l)
    })
    return () => {
      cancelled = true
    }
  }, [deal.id])

  const message = `Mình đã cọc ${formatUsdcAmount(deal.amount)} USDC qua PledgePay cho đơn #${deal.id.toString()}. Bạn mở link, kết nối ví người bán, giao hàng xong bấm "Tôi đã giao hàng":`

  const copy = async () => {
    if (!link) return
    try {
      await navigator.clipboard.writeText(link)
      toast.success('Đã sao chép link giao dịch')
    } catch {
      toast.error('Không sao chép được. Hãy chọn và sao chép link thủ công.')
    }
  }

  return (
    <div className="inner space-y-3 p-4">
      <div className="text-sm font-semibold" style={{ color: 'var(--ink)' }}>Gửi link cho đối tác</div>
      <div className="mono truncate text-xs" style={{ color: 'var(--muted)' }}>{link ?? 'Đang tạo link...'}</div>
      <div className="flex gap-2">
        <button
          type="button"
          disabled={!link}
          onClick={() => void copy()}
          className="flex min-h-11 flex-1 items-center justify-center gap-2 rounded-xl text-sm font-semibold disabled:opacity-40"
          style={{ background: 'var(--surface-muted)', color: 'var(--ink)' }}
        >
          <Copy className="size-4" /> Sao chép
        </button>
        {link ? (
          <a
            href={`https://t.me/share/url?url=${encodeURIComponent(link)}&text=${encodeURIComponent(message)}`}
            target="_blank"
            rel="noopener noreferrer"
            className="flex min-h-11 flex-1 items-center justify-center gap-2 rounded-xl text-sm font-semibold"
            style={{ background: 'var(--accent)', color: '#fff' }}
          >
            <Send className="size-4" /> Telegram
          </a>
        ) : (
          <span className="flex min-h-11 flex-1 items-center justify-center gap-2 rounded-xl text-sm font-semibold opacity-40" style={{ background: 'var(--accent)', color: '#fff' }}>
            <Send className="size-4" /> Telegram
          </span>
        )}
      </div>
    </div>
  )
}

export function DealDetail({ id, onBack }: { id: bigint; onBack: () => void }) {
  const { address } = useAccount()
  const now = useNow()
  const { deal, claimable, isLoading, notFound } = useDeal(id, address)

  return (
    <div className="space-y-4">
      <button
        type="button"
        onClick={onBack}
        className="flex min-h-11 items-center gap-1.5 text-sm font-semibold"
        style={{ color: 'var(--ink-2)' }}
      >
        <ArrowLeft className="size-4" /> Giao dịch của tôi
      </button>

      {isLoading && <div className="card h-64 animate-pulse" aria-busy="true" />}

      {notFound && !isLoading && (
        <div className="card p-6 text-center text-sm" style={{ color: 'var(--muted)' }}>
          Không tìm thấy giao dịch #{id.toString()}. Kiểm tra lại link hoặc mã giao dịch.
        </div>
      )}

      {deal && (
        <section className="card overflow-hidden">
          <div className="h-1" style={{ background: 'var(--spectral)' }} />
          <div className="space-y-5 p-5">
            <div>
              <div className="flex items-center justify-between">
                <span className="text-xs font-semibold" style={{ color: 'var(--subtle)' }}>Giao dịch #{deal.id.toString()}</span>
                <StatusBadge meta={statusMeta(deal.status)} />
              </div>
              <div className="mt-3 flex items-baseline gap-1.5">
                <span className="display text-4xl font-bold tabular-nums" style={{ color: 'var(--ink)' }}>
                  {formatUsdcAmount(deal.amount)}
                </span>
                <span className="text-lg font-medium" style={{ color: 'var(--subtle)' }}>USDC</span>
              </div>
              <p className="mt-1 text-sm text-pretty" style={{ color: 'var(--muted)' }}>{deal.note || 'Không có ghi chú'}</p>
            </div>

            <Steps status={deal.status} />

            <div className="flex gap-2">
              <Party role="Người mua" address={deal.buyer} isYou={!!address && address.toLowerCase() === deal.buyer.toLowerCase()} />
              <Party role="Người bán" address={deal.seller} isYou={!!address && address.toLowerCase() === deal.seller.toLowerCase()} />
            </div>

            <DealActions deal={deal} me={address} claimable={claimable} now={now} />

            {deal.status === Status.Funded && address?.toLowerCase() === deal.buyer.toLowerCase() && <ShareBox deal={deal} />}

            <a
              href={buildAddressExplorerUrl(CHAIN_ID, VICOC_ADDRESS)}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex items-center gap-1 text-xs"
              style={{ color: 'var(--subtle)' }}
            >
              Xem hợp đồng PledgePay trên explorer <ExternalLink className="size-3" />
            </a>
          </div>
        </section>
      )}
    </div>
  )
}
