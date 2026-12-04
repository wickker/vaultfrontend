import { argon2id } from 'hash-wasm'
import { utf8 } from './bytes'
import { KdfParams, VaultCryptoError } from './types'

export const DEFAULT_KDF_PARAMS: KdfParams = {
  algorithm: 'argon2id',
  memory_kib: 19456,
  iterations: 2,
  parallelism: 1,
}

export const SALT_BYTES = 16

const inRange = (value: unknown, min: number, max: number) =>
  Number.isInteger(value) &&
  (value as number) >= min &&
  (value as number) <= max

export const assertKdfParams = (params: KdfParams): void => {
  const ok =
    params.algorithm === 'argon2id' &&
    inRange(params.memory_kib, 7168, 1048576) &&
    inRange(params.iterations, 1, 16) &&
    inRange(params.parallelism, 1, 8)
  if (!ok) throw new VaultCryptoError('unsupported', 'kdf params out of range')
}

export const deriveWrappingKey = async (
  password: string,
  salt: Uint8Array,
  params: KdfParams
): Promise<CryptoKey> => {
  assertKdfParams(params)
  if (salt.length !== SALT_BYTES) {
    throw new VaultCryptoError('malformed', 'salt must be 16 bytes')
  }
  const raw = await argon2id({
    password: utf8(password),
    salt,
    memorySize: params.memory_kib,
    iterations: params.iterations,
    parallelism: params.parallelism,
    hashLength: 32,
    outputType: 'binary',
  })
  try {
    return await crypto.subtle.importKey('raw', raw, 'AES-GCM', false, [
      'encrypt',
      'decrypt',
    ])
  } finally {
    raw.fill(0)
  }
}
