import { readFileSync } from 'node:fs'
import { argon2id } from 'hash-wasm'
import { KeyBundleSchema } from '../../../../../src/@types/keys'

const bundle = KeyBundleSchema.omit({ has_verifier: true }).parse(
  JSON.parse(readFileSync(process.env.BUNDLE_FILE!, 'utf8'))
)
const password = process.env.PW!
const enc = new TextEncoder()
const bytes = (b64: string) => new Uint8Array(Buffer.from(b64, 'base64'))

const wrapRaw = await argon2id({
  password: enc.encode(password),
  salt: bytes(bundle.kdf_salt),
  memorySize: bundle.kdf_params.memory_kib,
  iterations: bundle.kdf_params.iterations,
  parallelism: bundle.kdf_params.parallelism,
  hashLength: 32,
  outputType: 'binary',
})
const wrapKey = await crypto.subtle.importKey(
  'raw',
  wrapRaw,
  'AES-GCM',
  false,
  ['decrypt']
)
const wrapped = bytes(bundle.wrapped_key_password)
const vaultRaw = new Uint8Array(
  await crypto.subtle.decrypt(
    {
      name: 'AES-GCM',
      iv: wrapped.slice(0, 12),
      additionalData: enc.encode('vault-key-v1:password'),
    },
    wrapKey,
    wrapped.slice(12)
  )
)

const forms = (label: string, raw: Uint8Array) => {
  const b = Buffer.from(raw)
  console.log(`${label} hex:${b.toString('hex')}`)
  console.log(`${label} base64:${b.toString('base64')}`)
  console.log(`${label} base64url:${b.toString('base64url')}`)
  console.log(`${label} bytes:${Array.from(raw).join(',')}`)
}
forms('vault key', vaultRaw)
forms('derived key', wrapRaw)
