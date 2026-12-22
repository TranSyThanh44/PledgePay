import { BaseError, ContractFunctionRevertedError, UserRejectedRequestError } from 'viem'
import { CHAIN_ID, Status } from '@/lib/vicoc'
import { Amount, formatAmount, usdcDecimalsFor } from '@/onchain-money'

export const shortAddress = (addr: string) => `${addr.slice(0, 6)}...${addr.slice(-4)}`

/** Hiển thị USDC (6 chữ số thập phân) với tối thiểu 2 chữ số sau dấu chấm. */
export function formatUsdcAmount(raw: bigint): string {
  const text = formatAmount(CHAIN_ID, Amount.fromRaw(raw, usdcDecimalsFor(CHAIN_ID)))
  const [whole, fraction = ''] = text.split('.')
  return `${whole}.${fraction.padEnd(2, '0')}`
}

export interface StatusMeta {
  label: string
  tone: 'wait' | 'ok' | 'warn' | 'bad' | 'done'
}

export function statusMeta(status: number): StatusMeta {
  switch (status) {
    case Status.Funded:
      return { label: 'Đã cọc, chờ giao hàng', tone: 'wait' }
    case Status.Shipped:
      return { label: 'Đang giao, chờ người mua xác nhận', tone: 'wait' }
    case Status.Completed:
      return { label: 'Hoàn tất, tiền đã về người bán', tone: 'ok' }
    case Status.Refunded:
      return { label: 'Đã hoàn tiền cho người mua', tone: 'done' }
    case Status.Disputed:
      return { label: 'Đang khiếu nại', tone: 'bad' }
    case Status.Resolved:
      return { label: 'Khiếu nại đã giải quyết', tone: 'done' }
    default:
      return { label: 'Không xác định', tone: 'warn' }
  }
}

export function formatDuration(totalSeconds: number): string {
  const s = Math.max(0, Math.floor(totalSeconds))
  const d = Math.floor(s / 86400)
  const h = Math.floor((s % 86400) / 3600)
  const m = Math.floor((s % 3600) / 60)
  if (d > 0) return h > 0 ? `${d} ngày ${h} giờ` : `${d} ngày`
  if (h > 0) return m > 0 ? `${h} giờ ${m} phút` : `${h} giờ`
  if (m > 0) return `${m} phút`
  return 'dưới 1 phút'
}

export function formatDateTime(unixSeconds: number): string {
  return new Date(unixSeconds * 1000).toLocaleString('vi-VN', {
    hour: '2-digit',
    minute: '2-digit',
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
  })
}

const REVERT_MESSAGES: Record<string, string> = {
  ZeroAddress: 'Địa chỉ ví không hợp lệ.',
  InvalidSeller: 'Không thể tự cọc cho chính mình.',
  InvalidAmount: 'Số tiền không hợp lệ (tối thiểu 0.01 USDC).',
  InvalidWindow: 'Thời hạn phải từ 1 giờ đến 30 ngày.',
  NoteTooLong: 'Ghi chú quá dài (tối đa 140 byte).',
  DealNotFound: 'Không tìm thấy giao dịch này.',
  NotBuyer: 'Chỉ người mua mới làm được thao tác này.',
  NotSeller: 'Chỉ người bán mới làm được thao tác này.',
  NotParticipant: 'Chỉ người mua hoặc người bán mới làm được thao tác này.',
  WrongStatus: 'Trạng thái giao dịch đã thay đổi. Hãy tải lại trang.',
  TooEarly: 'Chưa đến thời điểm được phép làm thao tác này.',
  TooLate: 'Đã quá hạn giao hàng, người mua có thể rút lại tiền.',
  NothingToClaim: 'Không còn khoản nào để nhận.',
  DisputeWindowClosed: 'Đã hết thời gian khiếu nại.',
  TransferAmountMismatch: 'Số USDC nhận được không khớp. Thử lại sau.',
}

export function parseTxError(error: unknown): string | null {
  if (!(error instanceof BaseError)) return 'Có lỗi xảy ra. Vui lòng thử lại.'
  if (error.walk((e) => e instanceof UserRejectedRequestError)) return null
  const reverted = error.walk((e) => e instanceof ContractFunctionRevertedError)
  if (reverted instanceof ContractFunctionRevertedError && reverted.data) {
    const known = REVERT_MESSAGES[reverted.data.errorName]
    if (known) return known
  }
  const text = error.message.toLowerCase()
  if (text.includes('user rejected') || text.includes('user denied')) return null
  if (text.includes('insufficient funds') || text.includes('exceeds balance')) {
    return 'Không đủ USDC. Nhận thêm USDC test bằng nút "Get test USDC" của Arc Studio.'
  }
  if (text.includes('network') || text.includes('timeout')) return 'Lỗi mạng. Kiểm tra kết nối và thử lại.'
  return 'Giao dịch thất bại. Vui lòng thử lại.'
}
