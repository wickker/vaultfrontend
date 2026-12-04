import { concat, randomBytes } from './bytes'
import { VaultCryptoError } from './types'

export const IV_BYTES = 12
export const TAG_BYTES = 16

export const seal = async (
  key: CryptoKey,
  plaintext: Uint8Array,
  additionalData: Uint8Array
): Promise<Uint8Array> => {
  const iv = randomBytes(IV_BYTES)
  const sealed = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv, additionalData },
    key,
    plaintext
  )
  return concat(iv, new Uint8Array(sealed))
}

export const open = async (
  key: CryptoKey,
  blob: Uint8Array,
  additionalData: Uint8Array
): Promise<Uint8Array> => {
  if (blob.length < IV_BYTES + TAG_BYTES) {
    throw new VaultCryptoError('malformed', 'ciphertext is too short')
  }
  try {
    const plain = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: blob.slice(0, IV_BYTES), additionalData },
      key,
      blob.slice(IV_BYTES)
    )
    return new Uint8Array(plain)
  } catch {
    throw new VaultCryptoError('wrong-key', 'decryption failed')
  }
}
