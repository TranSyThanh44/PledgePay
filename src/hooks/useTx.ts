import { useCallback, useState } from 'react'
import { erc20Abi, type Address, type Hash } from 'viem'
import { useAccount, usePublicClient, useSwitchChain, useWriteContract } from 'wagmi'
import { useQueryClient } from '@tanstack/react-query'
import { CHAIN_ID, USDC_ADDRESS, VICOC_ADDRESS, vicocAbi } from '@/lib/vicoc'
import { parseTxError } from '@/lib/format'

export type TxPhase = 'idle' | 'wallet' | 'confirming' | 'success' | 'error'

export type IdAction =
  | 'markShipped'
  | 'confirmReceived'
  | 'claimAfterWindow'
  | 'refundExpired'
  | 'sellerRefund'
  | 'openDispute'
  | 'resolveExpiredDispute'
  | 'claim'

export type TxRequest =
  | { kind: 'approve'; amount: bigint }
  | {
      kind: 'createDeal'
      seller: Address
      amount: bigint
      shipWindow: number
      confirmWindow: number
      note: string
    }
  | { kind: 'id'; action: IdAction; id: bigint }

/** Gửi một giao dịch thật, chờ biên nhận, rồi làm mới dữ liệu đã đọc. */
export function useTx() {
  const { chainId } = useAccount()
  const { switchChainAsync } = useSwitchChain()
  const { writeContractAsync } = useWriteContract()
  const publicClient = usePublicClient({ chainId: CHAIN_ID })
  const queryClient = useQueryClient()

  const [phase, setPhase] = useState<TxPhase>('idle')
  const [hash, setHash] = useState<Hash | undefined>()
  const [error, setError] = useState<string | null>(null)

  const send = useCallback(
    (request: TxRequest): Promise<Hash> => {
      const base = { address: VICOC_ADDRESS, abi: vicocAbi, chainId: CHAIN_ID } as const
      if (request.kind === 'approve') {
        return writeContractAsync({
          address: USDC_ADDRESS,
          abi: erc20Abi,
          chainId: CHAIN_ID,
          functionName: 'approve',
          args: [VICOC_ADDRESS, request.amount],
        })
      }
      if (request.kind === 'createDeal') {
        return writeContractAsync({
          ...base,
          functionName: 'createDeal',
          args: [request.seller, request.amount, request.shipWindow, request.confirmWindow, request.note],
        })
      }
      const { id } = request
      switch (request.action) {
        case 'markShipped':
          return writeContractAsync({ ...base, functionName: 'markShipped', args: [id] })
        case 'confirmReceived':
          return writeContractAsync({ ...base, functionName: 'confirmReceived', args: [id] })
        case 'claimAfterWindow':
          return writeContractAsync({ ...base, functionName: 'claimAfterWindow', args: [id] })
        case 'refundExpired':
          return writeContractAsync({ ...base, functionName: 'refundExpired', args: [id] })
        case 'sellerRefund':
          return writeContractAsync({ ...base, functionName: 'sellerRefund', args: [id] })
        case 'openDispute':
          return writeContractAsync({ ...base, functionName: 'openDispute', args: [id] })
        case 'resolveExpiredDispute':
          return writeContractAsync({ ...base, functionName: 'resolveExpiredDispute', args: [id] })
        case 'claim':
          return writeContractAsync({ ...base, functionName: 'claim', args: [id] })
      }
    },
    [writeContractAsync],
  )

  const run = useCallback(
    async (request: TxRequest): Promise<boolean> => {
      setError(null)
      setHash(undefined)
      try {
        if (chainId !== CHAIN_ID) await switchChainAsync({ chainId: CHAIN_ID })
        setPhase('wallet')
        const txHash = await send(request)
        setHash(txHash)
        setPhase('confirming')
        const receipt = await publicClient?.waitForTransactionReceipt({ hash: txHash })
        if (!receipt || receipt.status !== 'success') throw new Error('reverted')
        await queryClient.invalidateQueries()
        setPhase('success')
        return true
      } catch (e) {
        const message = parseTxError(e)
        setError(message)
        setPhase(message ? 'error' : 'idle')
        return false
      }
    },
    [chainId, publicClient, queryClient, send, switchChainAsync],
  )

  const reset = useCallback(() => {
    setPhase('idle')
    setHash(undefined)
    setError(null)
  }, [])

  return { run, reset, phase, hash, error, busy: phase === 'wallet' || phase === 'confirming' }
}
