import { open, seal } from './aesgcm'
import { concat, fromBase64, fromUtf8, toBase64, utf8 } from './bytes'
import { VaultCryptoError, VaultKey } from './types'

export type RowId = number | 'pending'

export type FieldContext = {
  userId: string
  table: 'categories' | 'items' | 'records' | 'record_types'
  rowId: RowId
  field: 'name' | 'value'
  encVersion: 2
}

const FIELD_AD_LABEL = utf8('vault-field-v1')

/**
 * Additional data bytes for a field, in this order:
 *   "vault-field-v1" (14 ASCII bytes)
 *   userId, table: each a uint32 big-endian byte length, then the UTF-8 bytes
 *   rowId: 1 tag byte. 0x00 is the placeholder 'pending' row, nothing follows.
 *          0x01 is a real row, followed by the ID as uint64 big-endian.
 *   field: uint32 big-endian byte length, then the UTF-8 bytes
 *   encVersion: uint32 big-endian
 * The length prefixes and the row tag keep two different contexts from
 * serializing to the same bytes. A real ID is a positive safe integer.
 */
export const serializeFieldContext = (context: FieldContext): Uint8Array => {
  const { rowId } = context
  if (rowId !== 'pending' && !(Number.isSafeInteger(rowId) && rowId > 0)) {
    throw new VaultCryptoError(
      'malformed',
      'row id must be positive or pending'
    )
  }
  const text = (value: string) => {
    const bytes = utf8(value)
    const out = new Uint8Array(4 + bytes.length)
    new DataView(out.buffer).setUint32(0, bytes.length)
    out.set(bytes, 4)
    return out
  }
  const row = new Uint8Array(rowId === 'pending' ? 1 : 9)
  if (rowId !== 'pending') {
    row[0] = 1
    new DataView(row.buffer).setBigUint64(1, BigInt(rowId))
  }
  const version = new Uint8Array(4)
  new DataView(version.buffer).setUint32(0, context.encVersion)
  return concat(
    FIELD_AD_LABEL,
    text(context.userId),
    text(context.table),
    row,
    text(context.field),
    version
  )
}

export const encryptField = async (
  key: VaultKey,
  plaintext: string,
  context: FieldContext
): Promise<string> =>
  toBase64(await seal(key, utf8(plaintext), serializeFieldContext(context)))

export const decryptField = async (
  key: VaultKey,
  ciphertext: string,
  context: FieldContext
): Promise<string> =>
  fromUtf8(
    await open(key, fromBase64(ciphertext), serializeFieldContext(context))
  )
