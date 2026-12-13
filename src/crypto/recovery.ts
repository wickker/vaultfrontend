import { randomBytes } from './bytes'
import { utf8 } from './bytes'
import { RecoveryKey, VaultCryptoError } from './types'

export const RECOVERY_KEY_BYTES = 16
export const RECOVERY_AD = utf8('vault-key-v1:recovery')

const ALPHABET = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'
const CHARS = 26
const GROUP = 4

const isRecoveryKey = (bytes: Uint8Array): bytes is RecoveryKey =>
  bytes.length === RECOVERY_KEY_BYTES

export const generateRecoveryKey = (): RecoveryKey => {
  const key = randomBytes(RECOVERY_KEY_BYTES)
  if (!isRecoveryKey(key)) {
    throw new VaultCryptoError('malformed', 'recovery key has the wrong size')
  }
  return key
}

export const formatRecoveryKey = (key: RecoveryKey): string => {
  let bits = 0
  let value = 0
  let out = ''
  for (const byte of key) {
    value = (value << 8) | byte
    bits += 8
    while (bits >= 5) {
      out += ALPHABET[(value >>> (bits - 5)) & 31]
      bits -= 5
    }
    value &= (1 << bits) - 1
  }
  if (bits > 0) out += ALPHABET[(value << (5 - bits)) & 31]
  return out.match(new RegExp(`.{1,${GROUP}}`, 'g'))!.join('-')
}

export const parseRecoveryKey = (text: string): RecoveryKey => {
  const chars = text
    .toUpperCase()
    .replace(/[\s-]/g, '')
    .replace(/O/g, '0')
    .replace(/[IL]/g, '1')
  if (chars.length !== CHARS) {
    throw new VaultCryptoError('malformed', 'recovery key has the wrong length')
  }
  const bytes = new Uint8Array(RECOVERY_KEY_BYTES)
  let bits = 0
  let value = 0
  let index = 0
  for (const char of chars) {
    const digit = ALPHABET.indexOf(char)
    if (digit < 0) {
      throw new VaultCryptoError(
        'malformed',
        'recovery key has a bad character'
      )
    }
    value = (value << 5) | digit
    bits += 5
    if (bits >= 8) {
      bytes[index++] = (value >>> (bits - 8)) & 255
      bits -= 8
      value &= (1 << bits) - 1
    }
  }
  if (value !== 0) {
    throw new VaultCryptoError('malformed', 'recovery key has stray bits')
  }
  if (!isRecoveryKey(bytes)) {
    throw new VaultCryptoError('malformed', 'recovery key has the wrong size')
  }
  return bytes
}

export const deriveRecoveryWrappingKey = async (
  key: RecoveryKey
): Promise<CryptoKey> => {
  if (key.length !== RECOVERY_KEY_BYTES) {
    throw new VaultCryptoError('malformed', 'recovery key must be 16 bytes')
  }
  const material = await crypto.subtle.importKey('raw', key, 'HKDF', false, [
    'deriveKey',
  ])
  return crypto.subtle.deriveKey(
    {
      name: 'HKDF',
      hash: 'SHA-256',
      salt: new Uint8Array(0),
      info: RECOVERY_AD,
    },
    material,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt']
  )
}
