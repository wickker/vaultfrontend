import {
  PropsWithChildren,
  useCallback,
  useEffect,
  useMemo,
  useState,
} from 'react'
import { useAuth } from '@clerk/react'
import { useQueryClient } from '@tanstack/react-query'
import { AUTO_LOCK_SECONDS } from './config'
import { VaultKeyContext } from './context'
import { watchIdle } from './idle'
import { VaultKey } from '@/crypto'
import { KEYS_QUERY_ROOT } from '@/utils/constants/queryKeys'

type Held = { userId: string; key: VaultKey | null; lockedByIdle: boolean }

const VaultKeyProvider = ({ children }: PropsWithChildren) => {
  const { isLoaded, userId } = useAuth()
  const queryClient = useQueryClient()
  const [held, setHeld] = useState<Held>()

  // Set during render, not in an effect, so the last user's key is gone before
  // anything renders for the next one.
  if (isLoaded && held && held.userId !== userId) setHeld(undefined)

  const mine = held && held.userId === userId ? held : undefined
  const vaultKey = mine?.key ?? null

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
      setHeld((h) => h && { ...h, key: null, lockedByIdle: true })
    )
  }, [vaultKey])

  const unlock = useCallback(
    (key: VaultKey) => {
      if (userId) setHeld({ userId, key, lockedByIdle: false })
    },
    [userId]
  )

  const value = useMemo(
    () => ({ vaultKey, lockedByIdle: mine?.lockedByIdle ?? false, unlock }),
    [vaultKey, mine?.lockedByIdle, unlock]
  )

  return (
    <VaultKeyContext.Provider value={value}>
      {children}
    </VaultKeyContext.Provider>
  )
}

export default VaultKeyProvider
