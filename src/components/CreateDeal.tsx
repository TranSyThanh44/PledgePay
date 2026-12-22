import { useMemo, useState } from 'react'
import { isAddress } from 'viem'
import { useAccount, usePublicClient } from 'wagmi'
import { ConnectKitButton } from 'connectkit'
import { ShieldCheck } from 'lucide-react'
import { TokenUSDC } from '@web3icons/react'
import { CHAIN_ID, VICOC_ADDRESS, vicocAbi } from '@/lib/vicoc'
import { Amount, parseAmount, usdcDecimalsFor } from '@/onchain-money'
import { useTx } from '@/hooks/useTx'
import { useUsdcAllowance, useUsdcBalance } from '@/hooks/useDeals'
import { ActionButton, TxStatus } from '@/components/ui'

const DAY = 86_400
const SHIP_OPTIONS = [1, 3, 7, 14]
const CONFIRM_OPTIONS = [1, 3, 7]
const AMOUNT_CHIPS = ['5', '10', '25', '50']
const MAX_NOTE_BYTES = 140

function DayPicker({ label, hint, options, value, onChange }: {
  label: string
  hint: string
  options: number[]
  value: number
  onChange: (v: number) => void
}) {
  return (
    <div>
      <div className="mb-1 text-xs font-semibold" style={{ color: 'var(--ink-2)' }}>{label}</div>
      <div className="flex gap-2" role="radiogroup" aria-label={label}>
        {options.map((d) => (
          <button
            key={d}
            type="button"
            role="radio"
            aria-checked={value === d}
            onClick={() => onChange(d)}
            className="min-h-11 flex-1 rounded-xl text-sm font-semibold transition-all"
            style={
              value === d
                ? { background: 'var(--accent)', color: '#fff', border: '1px solid var(--accent)' }
                : { background: 'var(--surface-strong)', color: 'var(--ink)', border: '1px solid var(--border)' }
            }
          >
            {d} ngày
          </button>
        ))}
      </div>
      <p className="mt-1 text-xs" style={{ color: 'var(--muted)' }}>{hint}</p>
    </div>
  )
}

export function CreateDeal({ onCreated }: { onCreated: (id: bigint) => void }) {
  const { address, isConnected } = useAccount()
  const publicClient = usePublicClient({ chainId: CHAIN_ID })
  const balance = useUsdcBalance(address)
  const allowance = useUsdcAllowance(address)
  const tx = useTx()

  const [seller, setSeller] = useState('')
  const [amountText, setAmountText] = useState('')
  const [note, setNote] = useState('')
  const [shipDays, setShipDays] = useState(3)
  const [confirmDays, setConfirmDays] = useState(3)

  const decimals = usdcDecimalsFor(CHAIN_ID)
  const amount = useMemo<Amount | null>(() => {
    if (!amountText) return null
    try {
      const parsed = parseAmount(CHAIN_ID, amountText)
      return parsed.isPositive() ? parsed : null
    } catch {
      return null
    }
  }, [amountText])

  const noteBytes = new TextEncoder().encode(note).length
  const sellerTrim = seller.trim()
  const sellerValid = isAddress(sellerTrim)
  const sellerIsSelf = sellerValid && address !== undefined && sellerTrim.toLowerCase() === address.toLowerCase()
  const amountTooSmall = amount !== null && amount.raw < 10_000n
  const insufficient = amount !== null && balance.data !== undefined && amount.raw > balance.data
  const needsApproval = amount !== null && (allowance.data ?? 0n) < amount.raw

  const formReady = sellerValid && !sellerIsSelf && amount !== null && !amountTooSmall && !insufficient && noteBytes <= MAX_NOTE_BYTES

  const formattedBalance =
    balance.data !== undefined ? Amount.fromRaw(balance.data, decimals).toFixed(2) : undefined

  const submit = async () => {
    if (!formReady || !amount) return
    if (needsApproval) {
      await tx.run({ kind: 'approve', amount: amount.raw })
      await allowance.refetch()
      return
    }
    const ok = await tx.run({
      kind: 'createDeal',
      seller: sellerTrim,
      amount: amount.raw,
      shipWindow: shipDays * DAY,
      confirmWindow: confirmDays * DAY,
      note: note.trim(),
    })
    if (!ok || !address || !publicClient) return
    const ids = await publicClient.readContract({
      address: VICOC_ADDRESS,
      abi: vicocAbi,
      functionName: 'getUserDealIds',
      args: [address],
    })
    const last = ids[ids.length - 1]
    if (last !== undefined) onCreated(last)
  }

  const cta = needsApproval ? 'Bước 1/2: Cho phép dùng USDC' : 'Bước 2/2: Gửi USDC vào cọc'

  return (
    <section className="card overflow-hidden">
      <div className="h-1" style={{ background: 'var(--spectral)' }} />
      <div className="space-y-5 p-5">
        <div>
          <h2 className="display text-xl font-bold" style={{ color: 'var(--ink)' }}>Tạo cọc mới</h2>
          <p className="mt-1 text-sm text-pretty" style={{ color: 'var(--muted)' }}>
            Bạn gửi USDC vào cọc. Người bán giao hàng. Bạn bấm "Đã nhận hàng" thì tiền mới chuyển cho họ.
          </p>
        </div>

        <label className="block">
          <span className="mb-1 block text-xs font-semibold" style={{ color: 'var(--ink-2)' }}>Ví người bán</span>
          <div className="field inner flex items-center px-3">
            <input
              value={seller}
              onChange={(e) => setSeller(e.target.value)}
              placeholder="0x... (xin người bán gửi địa chỉ ví)"
              spellCheck={false}
              autoComplete="off"
              className="mono min-h-12 w-full bg-transparent text-sm outline-none"
              style={{ color: 'var(--ink)' }}
            />
          </div>
          {seller && !sellerValid && (
            <span className="mt-1 block text-xs" style={{ color: 'var(--danger)' }}>Địa chỉ ví chưa đúng.</span>
          )}
          {sellerIsSelf && (
            <span className="mt-1 block text-xs" style={{ color: 'var(--danger)' }}>Đây là ví của bạn. Hãy nhập ví người bán.</span>
          )}
        </label>

        <div>
          <div className="mb-1 text-xs font-semibold" style={{ color: 'var(--ink-2)' }}>Số tiền cọc</div>
          <div className="field inner px-4 py-3">
            <div className="flex items-baseline gap-2">
              <input
                inputMode="decimal"
                value={amountText}
                onChange={(e) => {
                  const v = e.target.value.replace(/[^0-9.]/g, '')
                  if (/^\d*\.?\d{0,6}$/.test(v)) setAmountText(v)
                }}
                placeholder="0.00"
                aria-label="Số tiền cọc (USDC)"
                className="display w-full bg-transparent text-4xl font-bold tabular-nums outline-none placeholder:text-slate-300"
                style={{ color: 'var(--ink)' }}
              />
              <span className="flex items-center gap-1.5 text-sm font-medium" style={{ color: 'var(--subtle)' }}>
                <TokenUSDC variant="branded" size={18} /> USDC
              </span>
            </div>
            <div className="mt-2 flex items-center justify-between text-xs tabular-nums" style={{ color: 'var(--subtle)' }}>
              <span>{isConnected ? (formattedBalance ? `Số dư: ${formattedBalance} USDC` : 'Đang tải số dư...') : 'Kết nối ví để xem số dư'}</span>
              <span className="flex gap-1.5">
                {AMOUNT_CHIPS.map((c) => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setAmountText(c)}
                    className="min-h-8 rounded-lg px-2.5 font-semibold"
                    style={{ background: 'var(--surface-muted)', color: 'var(--ink-2)' }}
                  >
                    {c}
                  </button>
                ))}
              </span>
            </div>
          </div>
          {amountTooSmall && <span className="mt-1 block text-xs" style={{ color: 'var(--danger)' }}>Tối thiểu 0.01 USDC.</span>}
          {insufficient && <span className="mt-1 block text-xs" style={{ color: 'var(--danger)' }}>Số dư không đủ. Dùng "Get test USDC" ở thanh bên của Arc Studio để nhận thêm.</span>}
        </div>

        <label className="block">
          <span className="mb-1 block text-xs font-semibold" style={{ color: 'var(--ink-2)' }}>Ghi chú món hàng</span>
          <div className="field inner px-3">
            <input
              value={note}
              onChange={(e) => setNote(e.target.value)}
              placeholder="VD: Áo khoác size M, bán trên Facebook"
              className="min-h-12 w-full bg-transparent text-sm outline-none"
              style={{ color: 'var(--ink)' }}
            />
          </div>
          <span className="mt-1 block text-xs tabular-nums" style={{ color: noteBytes > MAX_NOTE_BYTES ? 'var(--danger)' : 'var(--muted)' }}>
            {noteBytes}/{MAX_NOTE_BYTES} byte. Ghi chú hiển thị công khai trên chuỗi, đừng ghi số điện thoại hay địa chỉ nhà.
          </span>
        </label>

        <DayPicker
          label="Hạn giao hàng"
          hint="Quá hạn mà người bán chưa bấm giao, bạn rút lại toàn bộ tiền."
          options={SHIP_OPTIONS}
          value={shipDays}
          onChange={setShipDays}
        />
        <DayPicker
          label="Thời gian bạn kiểm hàng"
          hint="Sau khi người bán báo giao, quá hạn này mà bạn im lặng thì tiền tự về người bán."
          options={CONFIRM_OPTIONS}
          value={confirmDays}
          onChange={setConfirmDays}
        />

        {isConnected ? (
          <ActionButton onClick={() => void submit()} disabled={!formReady} loading={tx.busy}>
            {tx.phase === 'wallet' ? 'Xác nhận trong ví...' : tx.phase === 'confirming' ? 'Đang xác nhận...' : cta}
          </ActionButton>
        ) : (
          <ConnectKitButton.Custom>
            {({ show }) => <ActionButton onClick={show}>Kết nối ví</ActionButton>}
          </ConnectKitButton.Custom>
        )}
        <TxStatus phase={tx.phase} hash={tx.hash} error={tx.error} />

        <p className="flex items-start gap-2 text-xs text-pretty" style={{ color: 'var(--muted)' }}>
          <ShieldCheck className="mt-0.5 size-4 shrink-0" style={{ color: 'var(--success)' }} />
          Tiền nằm trong hợp đồng, không ai (kể cả PledgePay) rút được nếu chưa đủ điều kiện. Phí gas cũng trả bằng USDC.
        </p>
      </div>
    </section>
  )
}
