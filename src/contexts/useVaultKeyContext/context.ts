import { createContext, useContext } from 'react'
import { VaultKey } from '@/crypto'

export type VaultKeyContextSchema = {
  vaultKey: VaultKey | null
  lockedByIdle: boolean
  unlock: (key: VaultKey) => void
}

export const VaultKeyContext = createContext<VaultKeyContextSchema>({
  vaultKey: null,
  lockedByIdle: false,
  unlock: () => {},
})

export const useVaultKeyContext = () => useContext(VaultKeyContext)
