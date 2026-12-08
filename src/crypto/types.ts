declare const brand: unique symbol

type Brand<T, B extends string> = T & { readonly [brand]: B }

export type VaultKey = Brand<CryptoKey, 'VaultKey'>

export type KeyVerifier = Brand<string, 'KeyVerifier'>

export type RecoveryKey = Brand<Uint8Array, 'RecoveryKey'>

export type KdfParams = {
  algorithm: 'argon2id'
  memory_kib: number
  iterations: number
  parallelism: number
}

export type PasswordKeyCopy = {
  kdf_params: KdfParams
  kdf_salt: string
  wrapped_key_password: string
}

export type KeyBundle = PasswordKeyCopy & {
  version: 1
  wrapped_key_recovery: string
}

export type CryptoErrorCode = 'wrong-key' | 'malformed' | 'unsupported'

export class VaultCryptoError extends Error {
  constructor(
    readonly code: CryptoErrorCode,
    message: string
  ) {
    super(message)
    this.name = 'VaultCryptoError'
  }
}
