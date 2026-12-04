import { describe, expect, it } from 'vitest'
import { openRecoveryKey } from './recoveryKey'
import {
  DEFAULT_KDF_PARAMS,
  KeyBundle,
  RecoveryKey,
  createKeyBundle,
  formatRecoveryKey,
  generateRecoveryKey,
  resetPasswordWithRecoveryKey,
  unwrapWithPassword,
} from '@/crypto'

const FAST = { ...DEFAULT_KDF_PARAMS, memory_kib: 7168 }

describe('recovering with the recovery key', () => {
  let bundle: KeyBundle
  let recoveryKey: RecoveryKey

  it('creates a bundle to recover', async () => {
    const created = await createKeyBundle('old password for the test', FAST)
    bundle = created.bundle
    recoveryKey = created.recoveryKey
  })

  it('accepts the saved key however it is typed', async () => {
    const shown = formatRecoveryKey(recoveryKey)
    expect(await openRecoveryKey(bundle, shown)).toEqual(recoveryKey)
    expect(
      await openRecoveryKey(bundle, shown.replace(/-/g, ' ').toLowerCase())
    ).toEqual(recoveryKey)
  })

  it('refuses a wrong, malformed or empty key', async () => {
    expect(
      await openRecoveryKey(bundle, formatRecoveryKey(generateRecoveryKey()))
    ).toBeNull()
    expect(await openRecoveryKey(bundle, 'K7QF-2M9X')).toBeNull()
    expect(await openRecoveryKey(bundle, '')).toBeNull()
  })

  it('rewraps with a new salt and leaves the recovery copy alone', async () => {
    const { passwordCopy } = await resetPasswordWithRecoveryKey(
      bundle,
      recoveryKey,
      'new password for the test',
      FAST
    )
    expect(passwordCopy.kdf_salt).not.toBe(bundle.kdf_salt)
    expect(passwordCopy.wrapped_key_password).not.toBe(
      bundle.wrapped_key_password
    )
    const next = { ...bundle, ...passwordCopy }
    await unwrapWithPassword(next, 'new password for the test')
    await expect(
      unwrapWithPassword(next, 'old password for the test')
    ).rejects.toMatchObject({ code: 'wrong-key' })
    expect(next.wrapped_key_recovery).toBe(bundle.wrapped_key_recovery)
    expect(await openRecoveryKey(next, formatRecoveryKey(recoveryKey))).toEqual(
      recoveryKey
    )
  })
})
