import { argon2id as noble } from '@noble/hashes/argon2.js'
import { argon2id } from 'hash-wasm'
import { describe, expect, it, vi } from 'vitest'
import {
  DEFAULT_KDF_PARAMS,
  FieldContext,
  KeyBundle,
  VaultCryptoError,
  createKeyBundle,
  decryptField,
  encryptField,
  formatRecoveryKey,
  generateRecoveryKey,
  parseRecoveryKey,
  resetPasswordWithRecoveryKey,
  serializeFieldContext,
  unwrapWithPassword,
  unwrapWithRecoveryKey,
} from '@/crypto'

const FAST = { ...DEFAULT_KDF_PARAMS, memory_kib: 7168 }
const hex = (bytes: Uint8Array) => Buffer.from(bytes).toString('hex')
const b64Bytes = (text: string) => Buffer.from(text, 'base64')

const context: FieldContext = {
  userId: 'user_1',
  table: 'records',
  rowId: 42,
  field: 'value',
  encVersion: 2,
}

const fieldRoundTrip = async (
  key: Awaited<ReturnType<typeof createKeyBundle>>['vaultKey']
) => decryptField(key, await encryptField(key, 'hunter2', context), context)

describe('Argon2id', () => {
  const password = new Uint8Array(32).fill(1)
  const salt = new Uint8Array(16).fill(2)
  const secret = new Uint8Array(8).fill(3)
  const ad = new Uint8Array(12).fill(4)
  const rfcTag =
    '0d640df58d78766c08c037a34a8b53c9d01ef0452d75b65eb52520e96b01e659'

  it('the reference implementation reproduces the RFC 9106 vector', () => {
    const tag = noble(password, salt, {
      t: 3,
      m: 32,
      p: 4,
      dkLen: 32,
      key: secret,
      personalization: ad,
    })
    expect(hex(tag)).toBe(rfcTag)
  })

  it('hash-wasm matches the reference on the RFC inputs it can express', async () => {
    const options = { t: 3, m: 32, p: 4, dkLen: 32, key: secret }
    const expected = hex(noble(password, salt, options))
    const actual = await argon2id({
      password,
      salt,
      secret,
      iterations: 3,
      memorySize: 32,
      parallelism: 4,
      hashLength: 32,
      outputType: 'hex',
    })
    expect(actual).toBe(expected)
  })

  it('hash-wasm matches the reference at the default params', async () => {
    const pw = new TextEncoder().encode('correct horse')
    const expected = hex(noble(pw, salt, { t: 2, m: 19456, p: 1, dkLen: 32 }))
    const actual = await argon2id({
      password: pw,
      salt,
      iterations: 2,
      memorySize: 19456,
      parallelism: 1,
      hashLength: 32,
      outputType: 'hex',
    })
    expect(actual).toBe(expected)
  })
})

describe('key bundle', () => {
  it('matches every keys.md shape rule at the default params', async () => {
    const { bundle } = await createKeyBundle('pw')
    expect(Object.keys(bundle).sort()).toEqual([
      'kdf_params',
      'kdf_salt',
      'version',
      'wrapped_key_password',
      'wrapped_key_recovery',
    ])
    expect(bundle.version).toBe(1)
    expect(bundle.kdf_params).toEqual({
      algorithm: 'argon2id',
      memory_kib: 19456,
      iterations: 2,
      parallelism: 1,
    })
    expect(Object.keys(bundle.kdf_params).sort()).toEqual([
      'algorithm',
      'iterations',
      'memory_kib',
      'parallelism',
    ])
    expect(bundle.kdf_salt).toHaveLength(24)
    expect(bundle.kdf_salt).toMatch(/^[A-Za-z0-9+/]{22}==$/)
    expect(b64Bytes(bundle.kdf_salt).toString('base64')).toBe(bundle.kdf_salt)
    for (const wrapped of [
      bundle.wrapped_key_password,
      bundle.wrapped_key_recovery,
    ]) {
      expect(wrapped).toHaveLength(80)
      expect(wrapped).toMatch(/^[A-Za-z0-9+/]{79}=$|^[A-Za-z0-9+/]{80}$/)
      expect(wrapped).not.toContain('\n')
      expect(b64Bytes(wrapped)).toHaveLength(60)
      expect(b64Bytes(wrapped).toString('base64')).toBe(wrapped)
    }
  })

  it('round trips through the password and the recovery key', async () => {
    const { bundle, vaultKey, recoveryKey } = await createKeyBundle('pw', FAST)
    const ct = await encryptField(vaultKey, 'secret', context)
    for (const { vaultKey: key } of [
      await unwrapWithPassword(bundle, 'pw'),
      await unwrapWithRecoveryKey(bundle, recoveryKey),
    ]) {
      expect(await decryptField(key, ct, context)).toBe('secret')
    }
    expect(vaultKey.extractable).toBe(false)
  })

  it('fails to unwrap with the wrong password or recovery key', async () => {
    const { bundle } = await createKeyBundle('pw', FAST)
    await expect(unwrapWithPassword(bundle, 'nope')).rejects.toMatchObject({
      code: 'wrong-key',
    })
    await expect(
      unwrapWithRecoveryKey(bundle, generateRecoveryKey())
    ).rejects.toMatchObject({ code: 'wrong-key' })
  })

  it('rejects a swapped wrapped key, out of range params and a bad version', async () => {
    const { bundle } = await createKeyBundle('pw', FAST)
    const swapped = {
      ...bundle,
      wrapped_key_password: bundle.wrapped_key_recovery,
    }
    await expect(unwrapWithPassword(swapped, 'pw')).rejects.toBeInstanceOf(
      VaultCryptoError
    )
    const huge: KeyBundle = {
      ...bundle,
      kdf_params: { ...bundle.kdf_params, memory_kib: 4_000_000 },
    }
    await expect(unwrapWithPassword(huge, 'pw')).rejects.toMatchObject({
      code: 'unsupported',
    })
    await expect(
      unwrapWithPassword(Object.assign({}, bundle, { version: 2 }), 'pw')
    ).rejects.toMatchObject({ code: 'unsupported' })
  })

  it('resets the password with the recovery key', async () => {
    const { bundle, vaultKey, recoveryKey } = await createKeyBundle('old', FAST)
    const { passwordCopy } = await resetPasswordWithRecoveryKey(
      bundle,
      recoveryKey,
      'fresh',
      FAST
    )
    expect(passwordCopy.kdf_salt).not.toBe(bundle.kdf_salt)
    const { vaultKey: key } = await unwrapWithPassword(
      { ...bundle, ...passwordCopy },
      'fresh'
    )
    const ct = await encryptField(vaultKey, 'x', context)
    expect(await decryptField(key, ct, context)).toBe('x')
  })

  it('gives the same verifier for the same vault key however it is reached', async () => {
    const created = await createKeyBundle('pw', FAST)
    const reset = await resetPasswordWithRecoveryKey(
      created.bundle,
      created.recoveryKey,
      'fresh',
      FAST
    )
    const reached = [
      (await unwrapWithPassword(created.bundle, 'pw')).verifier,
      (await unwrapWithRecoveryKey(created.bundle, created.recoveryKey))
        .verifier,
      reset.verifier,
      (
        await unwrapWithPassword(
          { ...created.bundle, ...reset.passwordCopy },
          'fresh'
        )
      ).verifier,
    ]
    for (const verifier of reached) expect(verifier).toBe(created.verifier)
  })

  it('gives a different verifier for a different vault key', async () => {
    const a = await createKeyBundle('pw', FAST)
    const b = await createKeyBundle('pw', FAST)
    expect(a.verifier).not.toBe(b.verifier)
  })

  it('gives a verifier the API accepts', async () => {
    const { verifier } = await createKeyBundle('pw', FAST)
    expect(verifier).toMatch(/^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$/)
    expect(b64Bytes(verifier)).toHaveLength(32)
  })

  it('derives the verifier the server expects from a known vault key', async () => {
    const spy = vi
      .spyOn(crypto, 'getRandomValues')
      .mockImplementationOnce((array) => {
        if (array instanceof Uint8Array) {
          array.set(Uint8Array.from({ length: 32 }, (_, i) => i))
        }
        return array
      })
    try {
      const { verifier } = await createKeyBundle('pw', FAST)
      expect(verifier).toBe('yc0sO0kAIsGPHBZIryhU6Jwwk4ZjHBvShVF5y1BCwh0=')
    } finally {
      spy.mockRestore()
    }
  })

  it('uses a new salt and a new vault key every time', async () => {
    const a = await createKeyBundle('pw', FAST)
    const b = await createKeyBundle('pw', FAST)
    expect(a.bundle.kdf_salt).not.toBe(b.bundle.kdf_salt)
    expect(a.bundle.wrapped_key_password).not.toBe(
      b.bundle.wrapped_key_password
    )
    expect(await fieldRoundTrip(a.vaultKey)).toBe('hunter2')
  })
})

describe('recovery key', () => {
  it('formats and parses 128 random bits', () => {
    const key = generateRecoveryKey()
    expect(key).toHaveLength(16)
    const text = formatRecoveryKey(key)
    expect(text).toMatch(/^([0-9A-Z]{4}-){6}[0-9A-Z]{2}$/)
    expect(parseRecoveryKey(text)).toEqual(key)
    expect(parseRecoveryKey(text.toLowerCase().replace(/-/g, ' '))).toEqual(key)
  })

  it('rejects wrong length, bad characters and stray bits', () => {
    const text = formatRecoveryKey(generateRecoveryKey()).replace(/-/g, '')
    expect(() => parseRecoveryKey(text.slice(1))).toThrow(VaultCryptoError)
    expect(() => parseRecoveryKey('U' + text.slice(1))).toThrow(
      VaultCryptoError
    )
    expect(() => parseRecoveryKey('0'.repeat(25) + 'Z')).toThrow(
      VaultCryptoError
    )
  })
})

describe('field encryption', () => {
  const setup = async () => (await createKeyBundle('pw', FAST)).vaultKey

  it('fails to decrypt when any additional data field is swapped', async () => {
    const key = await setup()
    const ct = await encryptField(key, 'secret', context)
    const swaps: Partial<FieldContext>[] = [
      { userId: 'user_2' },
      { table: 'items' },
      { table: 'record_types' },
      { rowId: 43 },
      { field: 'name' },
    ]
    for (const swap of swaps) {
      await expect(
        decryptField(key, ct, { ...context, ...swap })
      ).rejects.toMatchObject({ code: 'wrong-key' })
    }
    await expect(
      decryptField(key, ct, Object.assign({}, context, { encVersion: 3 }))
    ).rejects.toBeInstanceOf(VaultCryptoError)
  })

  it('binds a pending row apart from any real row id', async () => {
    const key = await setup()
    const pending = { ...context, rowId: 'pending' as const }
    const ct = await encryptField(key, 'secret', pending)
    expect(await decryptField(key, ct, pending)).toBe('secret')
    await expect(decryptField(key, ct, context)).rejects.toMatchObject({
      code: 'wrong-key',
    })
    const real = await encryptField(key, 'secret', context)
    await expect(decryptField(key, real, pending)).rejects.toMatchObject({
      code: 'wrong-key',
    })
    expect(hex(serializeFieldContext(pending))).not.toBe(
      hex(serializeFieldContext(context))
    )
  })

  it('serializes the documented bytes and rejects invalid row ids', () => {
    const bytes = serializeFieldContext({
      userId: 'u',
      table: 'items',
      rowId: 7,
      field: 'name',
      encVersion: 2,
    })
    expect(hex(bytes)).toBe(
      Buffer.from('vault-field-v1').toString('hex') +
        '00000001' +
        '75' +
        '00000005' +
        Buffer.from('items').toString('hex') +
        '01' +
        '0000000000000007' +
        '00000004' +
        Buffer.from('name').toString('hex') +
        '00000002'
    )
    for (const rowId of [0, -1, 1.5, Number.MAX_SAFE_INTEGER + 1]) {
      expect(() => serializeFieldContext({ ...context, rowId })).toThrow(
        VaultCryptoError
      )
    }
  })

  it('uses a fresh nonce each time and carries utf-8', async () => {
    const key = await setup()
    const a = await encryptField(key, 'pässwörd ✓', context)
    const b = await encryptField(key, 'pässwörd ✓', context)
    expect(a).not.toBe(b)
    expect(await decryptField(key, a, context)).toBe('pässwörd ✓')
  })
})
