import { describe, expect, it } from 'vitest'
import { matchesRecoveryKey } from './confirm'
import { formatRecoveryKey, generateRecoveryKey } from '@/crypto'

describe('matchesRecoveryKey', () => {
  const key = generateRecoveryKey()
  const shown = formatRecoveryKey(key)

  it('accepts the shown key, and ignores dashes, spaces and case', () => {
    expect(matchesRecoveryKey(shown, key)).toBe(true)
    expect(matchesRecoveryKey(shown.replace(/-/g, '').toLowerCase(), key)).toBe(
      true
    )
    expect(matchesRecoveryKey(` ${shown.replace(/-/g, ' ')} `, key)).toBe(true)
  })

  it('refuses a changed, short or empty key', () => {
    const first = shown[0] === 'A' ? 'B' : 'A'
    expect(matchesRecoveryKey(first + shown.slice(1), key)).toBe(false)
    expect(matchesRecoveryKey(shown.slice(0, -2), key)).toBe(false)
    expect(matchesRecoveryKey('', key)).toBe(false)
  })
})
