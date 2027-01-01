import { open, seal } from './aesgcm'
import { fromBase64, randomBytes, toBase64, utf8 } from './bytes'
import {
  DEFAULT_KDF_PARAMS,
  SALT_BYTES,
  assertKdfParams,
  deriveWrappingKey,
} from './kdf'
import {
  RECOVERY_AD,
  deriveRecoveryWrappingKey,
  generateRecoveryKey,
} from './recovery'
import {
  KdfParams,
  KeyBundle,
  KeyVerifier,
  PasswordKeyCopy,
  RecoveryKey,
  VaultCryptoError,
  VaultKey,
} from './types'

const PASSWORD_AD = utf8('vault-key-v1:password')
const VERIFIER_INFO = utf8('vault-key-v1:verifier')
const VAULT_KEY_BYTES = 32
const WRAPPED_BYTES = 12 + VAULT_KEY_BYTES + 16

const isVaultKey = (key: CryptoKey): key is VaultKey =>
  key.type === 'secret' &&
  key.algorithm.name === 'AES-GCM' &&
  !key.extractable &&
  key.usages.includes('encrypt') &&
  key.usages.includes('decrypt')

const importVaultKey = async (raw: Uint8Array): Promise<VaultKey> => {
  const key = await crypto.subtle.importKey('raw', raw, 'AES-GCM', false, [
    'encrypt',
    'decrypt',
  ])
  if (!isVaultKey(key)) {
    throw new VaultCryptoError('unsupported', 'imported key is not a vault key')
  }
  return key
}

const isKeyVerifier = (text: string): text is KeyVerifier =>
  /^[A-Za-z0-9+/]{43}=$/.test(text)

const decodeWrapped = (text: string): Uint8Array => {
  const bytes = fromBase64(text)
  if (bytes.length !== WRAPPED_BYTES) {
    throw new VaultCryptoError('malformed', 'wrapped key must be 60 bytes')
  }
  return bytes
}

const assertBundle = (bundle: KeyBundle): void => {
  if (bundle.version !== 1) {
    throw new VaultCryptoError('unsupported', 'unknown key bundle version')
  }
  assertKdfParams(bundle.kdf_params)
}

const wrapWithPassword = async (
  vaultKeyBytes: Uint8Array,
  password: string,
  params: KdfParams
): Promise<PasswordKeyCopy> => {
  assertKdfParams(params)
  const salt = randomBytes(SALT_BYTES)
  const wrappingKey = await deriveWrappingKey(password, salt, params)
  const wrapped = await seal(wrappingKey, vaultKeyBytes, PASSWORD_AD)
  return {
    kdf_params: { ...params },
    kdf_salt: toBase64(salt),
    wrapped_key_password: toBase64(wrapped),
  }
}

const unwrapRawWithPassword = async (
  bundle: KeyBundle,
  password: string
): Promise<Uint8Array> => {
  assertBundle(bundle)
  const salt = fromBase64(bundle.kdf_salt)
  const wrapped = decodeWrapped(bundle.wrapped_key_password)
  const wrappingKey = await deriveWrappingKey(password, salt, bundle.kdf_params)
  return open(wrappingKey, wrapped, PASSWORD_AD)
}

const unwrapRawWithRecoveryKey = async (
  bundle: KeyBundle,
  recoveryKey: RecoveryKey
): Promise<Uint8Array> => {
  assertBundle(bundle)
  const wrapped = decodeWrapped(bundle.wrapped_key_recovery)
  const wrappingKey = await deriveRecoveryWrappingKey(recoveryKey)
  return open(wrappingKey, wrapped, RECOVERY_AD)
}

const deriveVerifier = async (raw: Uint8Array): Promise<KeyVerifier> => {
  const material = await crypto.subtle.importKey('raw', raw, 'HKDF', false, [
    'deriveBits',
  ])
  const bits = await crypto.subtle.deriveBits(
    {
      name: 'HKDF',
      hash: 'SHA-256',
      salt: new Uint8Array(0),
      info: VERIFIER_INFO,
    },
    material,
    256
  )
  const verifier = toBase64(new Uint8Array(bits))
  if (!isKeyVerifier(verifier)) {
    throw new VaultCryptoError('malformed', 'verifier must be 32 bytes')
  }
  return verifier
}

type VaultKeyAndVerifier = { vaultKey: VaultKey; verifier: KeyVerifier }

const finish = async <T>(
  raw: Uint8Array,
  build: (keyAndVerifier: VaultKeyAndVerifier) => Promise<T> | T
): Promise<T> => {
  try {
    return await build({
      vaultKey: await importVaultKey(raw),
      verifier: await deriveVerifier(raw),
    })
  } finally {
    raw.fill(0)
  }
}

export const createKeyBundle = async (
  password: string,
  params: KdfParams = DEFAULT_KDF_PARAMS
): Promise<{
  bundle: KeyBundle
  vaultKey: VaultKey
  recoveryKey: RecoveryKey
  verifier: KeyVerifier
}> => {
  const raw = randomBytes(VAULT_KEY_BYTES)
  const recoveryKey = generateRecoveryKey()
  try {
    const passwordCopy = await wrapWithPassword(raw, password, params)
    const recoveryWrappingKey = await deriveRecoveryWrappingKey(recoveryKey)
    const wrappedRecovery = await seal(recoveryWrappingKey, raw, RECOVERY_AD)
    const bundle: KeyBundle = {
      version: 1,
      ...passwordCopy,
      wrapped_key_recovery: toBase64(wrappedRecovery),
    }
    return await finish(raw, (keyAndVerifier) => ({
      bundle,
      recoveryKey,
      ...keyAndVerifier,
    }))
  } finally {
    raw.fill(0)
  }
}

export const unwrapWithPassword = async (
  bundle: KeyBundle,
  password: string
): Promise<VaultKeyAndVerifier> =>
  finish(
    await unwrapRawWithPassword(bundle, password),
    (keyAndVerifier) => keyAndVerifier
  )

export const unwrapWithRecoveryKey = async (
  bundle: KeyBundle,
  recoveryKey: RecoveryKey
): Promise<VaultKeyAndVerifier> =>
  finish(
    await unwrapRawWithRecoveryKey(bundle, recoveryKey),
    (keyAndVerifier) => keyAndVerifier
  )

export const resetPasswordWithRecoveryKey = async (
  bundle: KeyBundle,
  recoveryKey: RecoveryKey,
  newPassword: string,
  params: KdfParams = DEFAULT_KDF_PARAMS
): Promise<VaultKeyAndVerifier & { passwordCopy: PasswordKeyCopy }> => {
  const raw = await unwrapRawWithRecoveryKey(bundle, recoveryKey)
  return finish(raw, async (keyAndVerifier) => ({
    passwordCopy: await wrapWithPassword(raw, newPassword, params),
    ...keyAndVerifier,
  }))
}
