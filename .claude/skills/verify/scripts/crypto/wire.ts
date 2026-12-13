import { readFileSync, writeFileSync } from 'node:fs'
import { KeyBundleSchema } from '../../../../../src/@types/keys'
import {
  createKeyBundle,
  decryptField,
  encryptField,
  formatRecoveryKey,
  parseRecoveryKey,
  unwrapWithPassword,
  unwrapWithRecoveryKey,
} from '../../../../../src/crypto'
const dir = process.env.WIRE_DIR!
const ctx = {
  userId: 'wire',
  table: 'records',
  rowId: 1,
  field: 'value',
  encVersion: 2,
} as const
if (process.argv[2] === 'gen') {
  const { bundle, vaultKey, recoveryKey, verifier } = await createKeyBundle(
    'wire-check-password'
  )
  writeFileSync(`${dir}/bundle.json`, JSON.stringify(bundle))
  writeFileSync(`${dir}/verifier.txt`, verifier)
  writeFileSync(`${dir}/recovery.txt`, formatRecoveryKey(recoveryKey))
  writeFileSync(
    `${dir}/ct.txt`,
    await encryptField(vaultKey, 'wire-check-plaintext', ctx)
  )
} else {
  const got = KeyBundleSchema.omit({ has_verifier: true }).parse(
    JSON.parse(readFileSync(`${dir}/get.json`, 'utf8'))
  )
  const ct = readFileSync(`${dir}/ct.txt`, 'utf8')
  const { vaultKey: a } = await unwrapWithPassword(got, 'wire-check-password')
  const { vaultKey: b } = await unwrapWithRecoveryKey(
    got,
    parseRecoveryKey(readFileSync(`${dir}/recovery.txt`, 'utf8'))
  )
  console.log('password unwrap decrypts:', await decryptField(a, ct, ctx))
  console.log('recovery unwrap decrypts:', await decryptField(b, ct, ctx))
}
