import { useEffect, useMemo, useState } from 'react'
import { erc20Abi, type Address } from 'viem'
import { useReadContract, useReadContracts } from 'wagmi'
import { CHAIN_ID, USDC_ADDRESS, VICOC_ADDRESS, toDealData, vicocAbi, type DealData, type RawDeal } from '@/lib/vicoc'

const REFRESH_MS = 8_000

/** Giờ hiện tại theo giây, tự cập nhật để đồng hồ đếm ngược luôn đúng. */
export function useNow(intervalMs = 15_000): number {
  const [now, setNow] = useState(() => Math.floor(Date.now() / 1000))
  useEffect(() => {
    const timer = setInterval(() => setNow(Math.floor(Date.now() / 1000)), intervalMs)
    return () => clearInterval(timer)
  }, [intervalMs])
  return now
}

/** Danh sách giao dịch (mới nhất trước) mà ví này là người mua hoặc người bán. */
export function useMyDeals(address: Address | undefined) {
  const ids = useReadContract({
    address: VICOC_ADDRESS,
    abi: vicocAbi,
    functionName: 'getUserDealIds',
    args: address ? [address] : undefined,
    chainId: CHAIN_ID,
    query: { enabled: !!address, refetchInterval: REFRESH_MS },
  })

  const idList = useMemo(() => [...(ids.data ?? [])].reverse(), [ids.data])

  const details = useReadContracts({
    contracts: idList.map((id) => ({
      address: VICOC_ADDRESS,
      abi: vicocAbi,
      functionName: 'getDeal',
      args: [id],
      chainId: CHAIN_ID,
    })),
    query: { enabled: idList.length > 0, refetchInterval: REFRESH_MS },
  })

  const deals = useMemo<DealData[]>(() => {
    const out: DealData[] = []
    idList.forEach((id, i) => {
      const entry = details.data?.[i]
      if (entry?.status === 'success') out.push(toDealData(id, entry.result as unknown as RawDeal))
    })
    return out
  }, [idList, details.data])

  return {
    deals,
    isLoading: !!address && (ids.isLoading || (idList.length > 0 && details.isLoading)),
    isError: ids.isError || details.isError,
  }
}

/** Một giao dịch theo mã, kèm khoản tiền đang chờ rút của ví đang kết nối. */
export function useDeal(id: bigint | undefined, account: Address | undefined) {
  const deal = useReadContract({
    address: VICOC_ADDRESS,
    abi: vicocAbi,
    functionName: 'getDeal',
    args: id !== undefined ? [id] : undefined,
    chainId: CHAIN_ID,
    query: { enabled: id !== undefined, refetchInterval: REFRESH_MS, retry: false },
  })

  const claimable = useReadContract({
    address: VICOC_ADDRESS,
    abi: vicocAbi,
    functionName: 'claimable',
    args: id !== undefined && account ? [id, account] : undefined,
    chainId: CHAIN_ID,
    query: { enabled: id !== undefined && !!account, refetchInterval: REFRESH_MS },
  })

  const data = useMemo<DealData | undefined>(
    () =>
      id !== undefined && deal.data
        ? toDealData(id, deal.data)
        : undefined,
    [id, deal.data],
  )

  return {
    deal: data,
    claimable: claimable.data ?? 0n,
    isLoading: deal.isLoading,
    notFound: deal.isError,
  }
}

/** Số dư USDC (ERC-20, 6 chữ số thập phân) của ví. Cũng là số dư trả phí gas trên Arc. */
export function useUsdcBalance(address: Address | undefined) {
  return useReadContract({
    address: USDC_ADDRESS,
    abi: erc20Abi,
    functionName: 'balanceOf',
    args: address ? [address] : undefined,
    chainId: CHAIN_ID,
    query: { enabled: !!address, refetchInterval: REFRESH_MS },
  })
}

export function useUsdcAllowance(address: Address | undefined) {
  return useReadContract({
    address: USDC_ADDRESS,
    abi: erc20Abi,
    functionName: 'allowance',
    args: address ? [address, VICOC_ADDRESS] : undefined,
    chainId: CHAIN_ID,
    query: { enabled: !!address, refetchInterval: REFRESH_MS },
  })
}
