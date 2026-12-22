import { parseAbi, isAddress, type Address } from 'viem'
import { arcTestnet } from 'viem/chains'
import { getUsdc } from '@/onchain-facts'

export const CHAIN_ID = arcTestnet.id

const rawAddress = import.meta.env.VITE_VICOC_ADDRESS as string | undefined
if (!rawAddress || !isAddress(rawAddress)) {
  throw new Error('Thiếu VITE_VICOC_ADDRESS trong .env')
}
export const VICOC_ADDRESS: Address = rawAddress

const usdcFact = getUsdc(CHAIN_ID)
if (!usdcFact) throw new Error('Không tìm thấy USDC trên Arc Testnet')
export const USDC_ADDRESS: Address = usdcFact.address as Address

export const vicocAbi = parseAbi([
  'struct Deal { address buyer; address seller; uint128 amount; uint48 createdAt; uint48 shippedAt; uint48 disputedAt; uint32 shipWindow; uint32 confirmWindow; uint8 status; string note; }',
  'function createDeal(address seller, uint256 amount, uint32 shipWindow, uint32 confirmWindow, string note) returns (uint256 id)',
  'function markShipped(uint256 id)',
  'function confirmReceived(uint256 id)',
  'function claimAfterWindow(uint256 id)',
  'function refundExpired(uint256 id)',
  'function sellerRefund(uint256 id)',
  'function openDispute(uint256 id)',
  'function resolveExpiredDispute(uint256 id)',
  'function claim(uint256 id)',
  'function getDeal(uint256 id) view returns (Deal)',
  'function getUserDealIds(address user) view returns (uint256[])',
  'function claimable(uint256 id, address account) view returns (uint256)',
  'function arbiter() view returns (address)',
  'function nextDealId() view returns (uint256)',
  'error ZeroAddress()',
  'error InvalidSeller()',
  'error InvalidAmount()',
  'error InvalidWindow()',
  'error NoteTooLong()',
  'error DealNotFound()',
  'error NotBuyer()',
  'error NotSeller()',
  'error NotArbiter()',
  'error NotParticipant()',
  'error WrongStatus(uint8 actual)',
  'error TooEarly(uint256 eligibleAt)',
  'error TooLate(uint256 closedAt)',
  'error NothingToClaim()',
  'error DisputeWindowClosed(uint256 closedAt)',
  'error TransferAmountMismatch()',
])

/** Trạng thái giao dịch, khớp enum Status trong hợp đồng. */
export const Status = {
  None: 0,
  Funded: 1,
  Shipped: 2,
  Completed: 3,
  Refunded: 4,
  Disputed: 5,
  Resolved: 6,
} as const

/** Dữ liệu giao dịch đúng như hợp đồng trả về (struct Deal). */
export interface RawDeal {
  buyer: Address
  seller: Address
  amount: bigint
  createdAt: number
  shippedAt: number
  disputedAt: number
  shipWindow: number
  confirmWindow: number
  status: number
  note: string
}

export interface DealData extends RawDeal {
  id: bigint
}

export const DISPUTE_TIMEOUT_SECONDS = 30 * 24 * 60 * 60

export function toDealData(id: bigint, raw: RawDeal): DealData {
  return { id, ...raw }
}
