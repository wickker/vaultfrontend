import { PropsWithChildren, useEffect, useState } from 'react'
import { useAuth } from '@clerk/react'
import { useQueryClient } from '@tanstack/react-query'
import { AUTO_LOCK_SECONDS } from './config'
import { VaultKeyContext } from './context'
import { watchIdle } from './idle'
import { VaultKey } from '@/crypto'
import { KEYS_QUERY_ROOT } from '@/utils/constants/queryKeys'

type VaultKeyState = {
  userId: string
  key: VaultKey | null
  lockedByIdle: boolean
}

const VaultKeyProvider = ({ children }: PropsWithChildren) => {
  const { isLoaded, userId } = useAuth()
  const queryClient = useQueryClient()
  const [vaultKeyState, setVaultKeyState] = useState<VaultKeyState>()

  // Set during render, not in an effect, so the last user's key is gone before
  // anything renders for the next one.
  if (isLoaded && vaultKeyState && vaultKeyState.userId !== userId)
    setVaultKeyState(undefined)

  const currentUserKeyState =
    vaultKeyState && vaultKeyState.userId === userId ? vaultKeyState : undefined
  const vaultKey = currentUserKeyState?.key ?? null

  useEffect(() => {
    if (!vaultKey) return
    return () => {
      queryClient.removeQueries({
        predicate: (q) => q.queryKey[0] !== KEYS_QUERY_ROOT,
      })
      queryClient.getMutationCache().clear()
    }
  }, [vaultKey, queryClient])

  useEffect(() => {
    if (!vaultKey) return
    return watchIdle(window, AUTO_LOCK_SECONDS, () =>
      setVaultKeyState(
        (prev) => prev && { ...prev, key: null, lockedByIdle: true }
      )
    )
  }, [vaultKey])

  const unlock = (key: VaultKey) => {
    if (userId) setVaultKeyState({ userId, key, lockedByIdle: false })
  }

  return (
    <VaultKeyContext
      value={{
        vaultKey,
        lockedByIdle: currentUserKeyState?.lockedByIdle ?? false,
        unlock,
      }}
    >
      {children}
    </VaultKeyContext>
  )
}

export default VaultKeyProvider
