import { useAuth } from '@clerk/react'
import { useVaultKeyContext } from '@/contexts/useVaultKeyContext/context'
import { EncryptionScope } from '@/utils/functions/rows'

const useEncryptionScope = () => {
  const { userId } = useAuth()
  const { vaultKey } = useVaultKeyContext()
  const encryptionScope: EncryptionScope | null =
    userId && vaultKey ? { key: vaultKey, userId } : null

  const requireEncryptionScope = (): EncryptionScope => {
    if (!encryptionScope)
      throw new Error('Your vault is locked. Unlock it to continue.')
    return encryptionScope
  }

  return { encryptionScope, requireEncryptionScope }
}

export default useEncryptionScope
