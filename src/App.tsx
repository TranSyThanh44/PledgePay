import { useCallback, useState } from 'react'
import { useAccount } from 'wagmi'
import { BalanceCard } from '@/components/BalanceCard'
import { CreateDeal } from '@/components/CreateDeal'
import { DealDetail } from '@/components/DealDetail'
import { DealList } from '@/components/DealList'
import { Header } from '@/components/Header'
import { useMyDeals } from '@/hooks/useDeals'

type View = { kind: 'list' } | { kind: 'create' } | { kind: 'deal'; id: bigint }

/** Đọc mã giao dịch từ link chia sẻ (?deal=12) ngay lần render đầu. */
function initialView(): View {
  const raw = new URLSearchParams(window.location.search).get('deal')
  if (raw && /^\d{1,18}$/.test(raw)) return { kind: 'deal', id: BigInt(raw) }
  return { kind: 'list' }
}

function Tabs({ view, onSelect }: { view: View; onSelect: (k: 'list' | 'create') => void }) {
  const active = view.kind === 'create' ? 'create' : 'list'
  const tab = (key: 'list' | 'create', label: string) => (
    <button
      type="button"
      role="tab"
      aria-selected={active === key}
      onClick={() => onSelect(key)}
      className="min-h-11 flex-1 rounded-xl text-sm font-semibold transition-all"
      style={
        active === key
          ? { background: 'var(--accent)', color: '#fff' }
          : { background: 'transparent', color: 'var(--ink-2)' }
      }
    >
      {label}
    </button>
  )
  return (
    <div role="tablist" className="card flex gap-1 p-1">
      {tab('list', 'Giao dịch của tôi')}
      {tab('create', 'Tạo cọc mới')}
    </div>
  )
}

export default function App() {
  const { address } = useAccount()
  const { deals, isLoading } = useMyDeals(address)
  const [view, setView] = useState<View>(initialView)

  const go = useCallback((next: View) => {
    setView(next)
    const url = next.kind === 'deal' ? `/?deal=${next.id.toString()}` : '/'
    window.history.replaceState(null, '', url)
    window.scrollTo({ top: 0 })
  }, [])

  return (
    <div className="mx-auto min-h-dvh w-full max-w-md px-4 pb-24">
      <Header />
      <main className="space-y-4">
        {view.kind === 'deal' ? (
          <DealDetail id={view.id} onBack={() => go({ kind: 'list' })} />
        ) : (
          <>
            <BalanceCard />
            <Tabs view={view} onSelect={(k) => go({ kind: k })} />
            {view.kind === 'create' ? (
              <CreateDeal onCreated={(id) => go({ kind: 'deal', id })} />
            ) : address ? (
              <DealList
                deals={deals}
                me={address}
                isLoading={isLoading}
                onOpen={(id) => go({ kind: 'deal', id })}
                onCreate={() => go({ kind: 'create' })}
              />
            ) : (
              <div className="card px-6 py-8 text-center text-sm text-pretty" style={{ color: 'var(--muted)' }}>
                Kết nối ví để xem các giao dịch cọc của bạn, hoặc mở link người bán gửi để bắt đầu.
              </div>
            )}
          </>
        )}
      </main>
    </div>
  )
}
