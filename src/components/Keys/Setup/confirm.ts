import { RecoveryKey, parseRecoveryKey } from '@/crypto'

export const matchesRecoveryKey = (
  typedRecoveryKey: string,
  expected: RecoveryKey
): boolean => {
  try {
    const parsed = parseRecoveryKey(typedRecoveryKey)
    return parsed.every((byte, i) => byte === expected[i])
  } catch {
    return false
  }
}
