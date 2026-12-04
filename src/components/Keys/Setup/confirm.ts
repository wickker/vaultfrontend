import { RecoveryKey, parseRecoveryKey } from '@/crypto'

export const matchesRecoveryKey = (
  typed: string,
  expected: RecoveryKey
): boolean => {
  try {
    const parsed = parseRecoveryKey(typed)
    return parsed.every((byte, i) => byte === expected[i])
  } catch {
    return false
  }
}
