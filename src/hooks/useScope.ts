import { useAuth } from '@clerk/clerk-react'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import { Scope } from '@/utils/functions/rows'

const useScope = () => {
  const { userId } = useAuth()
  const { vaultKey } = useVaultKeyContext()
  const scope: Scope | null =
    userId && vaultKey ? { key: vaultKey, userId } : null

  const requireScope = (): Scope => {
    if (!scope) throw new Error('Your vault is locked. Unlock it to continue.')
    return scope
  }

  return { scope, requireScope }
}

export default useScope
