import {
  KeyBundle,
  RecoveryKey,
  VaultCryptoError,
  parseRecoveryKey,
  unwrapWithRecoveryKey,
} from '@/crypto'

export const openRecoveryKey = async (
  bundle: KeyBundle,
  typedRecoveryKey: string
): Promise<RecoveryKey | null> => {
  let key: RecoveryKey
  try {
    key = parseRecoveryKey(typedRecoveryKey)
  } catch (err) {
    if (err instanceof VaultCryptoError && err.code === 'malformed') return null
    throw err
  }
  try {
    await unwrapWithRecoveryKey(bundle, key)
    return key
  } catch (err) {
    if (err instanceof VaultCryptoError && err.code === 'wrong-key') return null
    throw err
  }
}
