import { Category, WireCategory } from '@/@types/categories'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { Item, WireItem } from '@/@types/items'
import {
  GetRecordsByItemResponse,
  Record,
  RecordTypeSchema,
  WireRecord,
  WireRecordsByItem,
} from '@/@types/records'
import {
  FieldContext,
  RowId,
  VaultCryptoError,
  VaultKey,
  decryptField,
  encryptField,
} from '@/crypto'
import { RecordType } from '@/utils/constants/enums'

export type Scope = { key: VaultKey; userId: string }

type Table = FieldContext['table']
type Field = FieldContext['field']

export class BindError extends Error {
  constructor() {
    super(
      "Not fully saved. Find “Couldn't decrypt” in the list, open it and save again."
    )
    this.name = 'BindError'
  }
}

const fieldContext = (
  scope: Scope,
  table: Table,
  rowId: RowId,
  field: Field
): FieldContext => ({
  userId: scope.userId,
  table,
  rowId,
  field,
  encVersion: CLIENT_ENC_VERSION,
})

export const sealField = (
  scope: Scope,
  table: Table,
  rowId: RowId,
  field: Field,
  plaintext: string
) =>
  encryptField(scope.key, plaintext, fieldContext(scope, table, rowId, field))

const unsealField = (
  scope: Scope,
  table: Table,
  rowId: RowId,
  field: Field,
  sealed: string
) => decryptField(scope.key, sealed, fieldContext(scope, table, rowId, field))

const openField = async (
  scope: Scope,
  table: Table,
  row: { id: number },
  field: Field,
  stored: string
): Promise<string | null> => {
  try {
    return await unsealField(scope, table, row.id, field, stored)
  } catch (err) {
    if (err instanceof VaultCryptoError) return null
    throw err
  }
}

export const openCategory = async (
  scope: Scope,
  wire: WireCategory
): Promise<Category> => {
  const name = await openField(scope, 'categories', wire, 'name', wire.name)
  return {
    id: wire.id,
    color: wire.color,
    name: name ?? '',
    unreadable: name === null,
  }
}

export const openItem = async (scope: Scope, wire: WireItem): Promise<Item> => {
  const name = await openField(scope, 'items', wire, 'name', wire.name)
  return {
    id: wire.id,
    category_id: wire.category_id,
    created_at: wire.created_at,
    name: name ?? '',
    unreadable: name === null,
  }
}

// A name that decrypts to something outside RecordType can only come from
// another client. The row stays visible and readable as a generic Secret.
const RecordNameSchema = RecordTypeSchema.catch(RecordType.SECRET)

export const openRecord = async (
  scope: Scope,
  wire: WireRecord
): Promise<Record> => {
  const [name, value] = await Promise.all([
    openField(scope, 'records', wire, 'name', wire.name),
    openField(scope, 'records', wire, 'value', wire.value),
  ])
  if (name === null || value === null) return { id: wire.id, unreadable: true }
  return {
    id: wire.id,
    name: RecordNameSchema.parse(name),
    value,
    unreadable: false,
  }
}

export const openRecordsByItem = async (
  scope: Scope,
  wire: WireRecordsByItem
): Promise<GetRecordsByItemResponse> => {
  const [name, records] = await Promise.all([
    openField(scope, 'items', wire, 'name', wire.name),
    Promise.all(wire.records.map((r) => openRecord(scope, r))),
  ])
  return {
    id: wire.id,
    name: name ?? '',
    unreadable: name === null,
    records: sortRecords(records),
  }
}

export const sortRecords = (records: Array<Record>) =>
  [...records].sort((a, b) => {
    if (a.unreadable || b.unreadable)
      return Number(a.unreadable) - Number(b.unreadable) || a.id - b.id
    return a.name.localeCompare(b.name) || a.id - b.id
  })

export const createThenBind = async <T extends { id: number }>(
  create: () => Promise<T>,
  bind: (id: number) => Promise<T>
): Promise<T> => {
  const created = await create()
  try {
    return await bind(created.id)
  } catch {
    throw new BindError()
  }
}
