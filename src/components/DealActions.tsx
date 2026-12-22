import { useState } from 'react'
import type { Address } from 'viem'
import { ConnectKitButton } from 'connectkit'
import { DISPUTE_TIMEOUT_SECONDS, Status, type DealData } from '@/lib/vicoc'
import { formatDateTime, formatDuration, formatUsdcAmount } from '@/lib/format'
import { useTx, type IdAction } from '@/hooks/useTx'
import { ActionButton, TxStatus } from '@/components/ui'

const CONFIRM_COPY: Partial<Record<IdAction, { title: string; body: string; cta: string }>> = {
  confirmReceived: {
    title: 'Xác nhận đã nhận hàng?',
    body: 'Tiền sẽ chuyển ngay cho người bán và không thể lấy lại.',
    cta: 'Đã nhận hàng, trả tiền',
  },
  openDispute: {
    title: 'Mở khiếu nại?',
    body: 'Tiền được giữ lại, người bán không thể tự nhận. Nếu không ai xử lý, sau 30 ngày tiền được chia đôi.',
    cta: 'Mở khiếu nại',
  },
  sellerRefund: {
    title: 'Hoàn tiền cho người mua?',
    body: 'Toàn bộ số tiền cọc sẽ quay về ví người mua và giao dịch kết thúc.',
    cta: 'Hoàn tiền',
  },
  markShipped: {
    title: 'Xác nhận đã giao hàng?',
    body: 'Người mua sẽ thấy hàng đang giao và có thời gian kiểm hàng trước khi tiền về bạn.',
    cta: 'Đã giao hàng',
  },
}

export function DealActions({
  deal,
  me,
  claimable,
  now,
}: {
  deal: DealData
  me: Address | undefined
  claimable: bigint
  now: number
}) {
  const tx = useTx()
  const [pending, setPending] = useState<IdAction | null>(null)

  if (!me) {
    return (
      <ConnectKitButton.Custom>
        {({ show }) => <ActionButton onClick={show}>Kết nối ví để thao tác</ActionButton>}
      </ConnectKitButton.Custom>
    )
  }

  const isBuyer = deal.buyer.toLowerCase() === me.toLowerCase()
  const isSeller = deal.seller.toLowerCase() === me.toLowerCase()

  if (!isBuyer && !isSeller) {
    return (
      <p className="text-sm text-pretty" style={{ color: 'var(--muted)' }}>
        Ví bạn đang dùng không thuộc giao dịch này. Hãy kết nối đúng ví người mua hoặc người bán để thao tác.
      </p>
    )
  }

  const shipDeadline = deal.createdAt + deal.shipWindow
  const confirmDeadline = deal.shippedAt + deal.confirmWindow
  const disputeExpiry = deal.disputedAt + DISPUTE_TIMEOUT_SECONDS

  const act = (action: IdAction): void => {
    void tx.run({ kind: 'id', action, id: deal.id })
  }
  const ask = (action: IdAction) => {
    tx.reset()
    setPending(action)
  }
  const go = (action: IdAction): void => {
    setPending(null)
    act(action)
  }

  const primary: { action: IdAction; label: string; needsConfirm: boolean } | null = (() => {
    if (deal.status === Status.Funded) {
      if (isBuyer) return { action: 'confirmReceived', label: 'Đã nhận hàng, trả tiền', needsConfirm: true }
      if (now < shipDeadline) return { action: 'markShipped', label: 'Tôi đã giao hàng', needsConfirm: true }
    }
    if (deal.status === Status.Shipped) {
      if (isBuyer) return { action: 'confirmReceived', label: 'Đã nhận hàng, trả tiền', needsConfirm: true }
      if (now >= confirmDeadline) return { action: 'claimAfterWindow', label: 'Nhận tiền', needsConfirm: false }
    }
    return null
  })()

  const secondary: { action: IdAction; label: string; variant: 'ghost' | 'danger'; needsConfirm: boolean }[] = []
  if (deal.status === Status.Funded && isBuyer && now >= shipDeadline) {
    secondary.push({ action: 'refundExpired', label: 'Người bán không giao: rút lại tiền', variant: 'ghost', needsConfirm: false })
  }
  if (deal.status === Status.Shipped && isBuyer && now < confirmDeadline) {
    secondary.push({ action: 'openDispute', label: 'Hàng có vấn đề: khiếu nại', variant: 'danger', needsConfirm: true })
  }
  if (isSeller && (deal.status === Status.Funded || deal.status === Status.Shipped || deal.status === Status.Disputed)) {
    secondary.push({ action: 'sellerRefund', label: 'Hoàn tiền cho người mua', variant: 'ghost', needsConfirm: true })
  }
  if (deal.status === Status.Disputed && now >= disputeExpiry) {
    secondary.push({ action: 'resolveExpiredDispute', label: 'Chia đôi tiền (quá 30 ngày)', variant: 'ghost', needsConfirm: false })
  }

  const hint = (() => {
    if (deal.status === Status.Funded) {
      if (isBuyer) {
        return now < shipDeadline
          ? `Chờ người bán giao hàng trước ${formatDateTime(shipDeadline)} (còn ${formatDuration(shipDeadline - now)}).`
          : 'Người bán đã quá hạn giao hàng. Bạn có thể rút lại toàn bộ tiền.'
      }
      return now < shipDeadline
        ? `Hãy giao hàng rồi bấm "Tôi đã giao hàng" trước ${formatDateTime(shipDeadline)}.`
        : 'Đã quá hạn giao hàng, người mua có thể rút lại tiền. Bạn có thể hoàn tiền chủ động.'
    }
    if (deal.status === Status.Shipped) {
      if (isBuyer) {
        return now < confirmDeadline
          ? `Kiểm hàng trước ${formatDateTime(confirmDeadline)} (còn ${formatDuration(confirmDeadline - now)}). Im lặng quá hạn thì tiền tự về người bán.`
          : 'Đã hết thời gian kiểm hàng. Người bán có thể nhận tiền.'
      }
      return now < confirmDeadline
        ? `Chờ người mua xác nhận. Nếu họ im lặng, bạn nhận tiền từ ${formatDateTime(confirmDeadline)} (còn ${formatDuration(confirmDeadline - now)}).`
        : 'Hết thời gian kiểm hàng, bạn có thể nhận tiền.'
    }
    if (deal.status === Status.Disputed) {
      return now < disputeExpiry
        ? `Đang khiếu nại. Nếu chưa ai giải quyết, từ ${formatDateTime(disputeExpiry)} mỗi bên có thể chia đôi tiền.`
        : 'Đã quá 30 ngày khiếu nại, mỗi bên có thể chia đôi tiền.'
    }
    return null
  })()

  const confirmCopy = pending ? CONFIRM_COPY[pending] : undefined

  return (
    <div className="space-y-3">
      {hint && <p className="text-sm text-pretty" style={{ color: 'var(--ink-2)' }}>{hint}</p>}

      {confirmCopy && pending ? (
        <div className="inner space-y-3 p-4">
          <div className="text-sm font-semibold" style={{ color: 'var(--ink)' }}>{confirmCopy.title}</div>
          <p className="text-xs text-pretty" style={{ color: 'var(--muted)' }}>{confirmCopy.body}</p>
          <div className="flex gap-2">
            <ActionButton variant="ghost" onClick={() => setPending(null)}>Hủy</ActionButton>
            <ActionButton onClick={() => go(pending)} loading={tx.busy}>{confirmCopy.cta}</ActionButton>
          </div>
        </div>
      ) : (
        <>
          {primary && (
            <ActionButton
              loading={tx.busy}
              onClick={() => (primary.needsConfirm ? ask(primary.action) : act(primary.action))}
            >
              {primary.label}
            </ActionButton>
          )}
          {secondary.map((s) => (
            <ActionButton
              key={s.action}
              variant={s.variant}
              disabled={tx.busy}
              onClick={() => (s.needsConfirm ? ask(s.action) : act(s.action))}
            >
              {s.label}
            </ActionButton>
          ))}
        </>
      )}

      {claimable > 0n && (
        <div className="inner space-y-2 p-4">
          <p className="text-sm text-pretty" style={{ color: 'var(--ink-2)' }}>
            Có {formatUsdcAmount(claimable)} USDC đang chờ bạn rút.
          </p>
          <ActionButton loading={tx.busy} onClick={() => act('claim')}>
            Rút {formatUsdcAmount(claimable)} USDC
          </ActionButton>
        </div>
      )}

      <TxStatus phase={tx.phase} hash={tx.hash} error={tx.error} />
    </div>
  )
}
