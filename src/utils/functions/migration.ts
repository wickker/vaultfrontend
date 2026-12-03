import { openItem, sealField, unsealField, Scope } from './rows'
import { WireCategory, WireCategoryRequest } from '@/@types/categories'
import { CLIENT_ENC_VERSION } from '@/@types/enc'
import { WireItem, WireItemRequest } from '@/@types/items'
import {
  WireRecord,
  WireRecordRequest,
  WireRecordsByItem,
} from '@/@types/records'

type Table = Parameters<typeof sealField>[1]
type Field = Parameters<typeof sealField>[3]

export type MigrationApi = {
  getCategories: () => Promise<Array<WireCategory>>
  getItems: () => Promise<Array<WireItem>>
  getRecordsByItem: (itemId: number) => Promise<WireRecordsByItem>
  updateCategory: (
    request: WireCategoryRequest & { id: number }
  ) => Promise<unknown>
  updateItem: (request: WireItemRequest & { id: number }) => Promise<unknown>
  updateRecord: (
    request: WireRecordRequest & { id: number }
  ) => Promise<unknown>
}

export type RowCrypto = {
  seal: typeof sealField
  unseal: typeof unsealField
}

const realCrypto: RowCrypto = { seal: sealField, unseal: unsealField }

type Row = {
  id: number
  enc_version: 1 | 2
  name: string
  value?: string
}

type Sealed = Partial<Record<Field, string>>

export type SkipReason = 'read' | 'seal' | 'write' | 'readback'

type Outcome =
  | { kind: 'upgraded' | 'current' | 'gone' }
  | { kind: 'skipped'; reason: SkipReason }
  | { kind: 'locked' }

export type SkippedRow = {
  table: Table
  id: number
  label: string
  reason: SkipReason
}

export type MigrationSummary = {
  upgraded: number
  current: number
  gone: number
  skipped: Array<SkippedRow>
  halted: boolean
  locked: boolean
}

type Target = {
  table: Table
  id: number
  label: string
  find: () => Promise<Row | undefined>
  pinned: (row: Row) => string
  put: (row: Row, sealed: Sealed) => Promise<unknown>
}

const fieldsOf = (row: Row): Array<[Field, string]> =>
  row.value === undefined
    ? [['name', row.name]]
    : [
        ['name', row.name],
        ['value', row.value],
      ]

const sealRow = async (
  scope: Scope,
  crypto: RowCrypto,
  target: Target,
  plain: Array<[Field, string]>
): Promise<Sealed> => {
  const sealed: Sealed = {}
  for (const [field, text] of plain) {
    sealed[field] = await crypto.seal(
      scope,
      target.table,
      target.id,
      field,
      text
    )
  }
  return sealed
}

const opensTo = async (
  scope: Scope,
  crypto: RowCrypto,
  target: Target,
  stored: Sealed,
  plain: Array<[Field, string]>
): Promise<boolean> => {
  for (const [field, text] of plain) {
    const ciphertext = stored[field]
    if (ciphertext === undefined) return false
    const opened = await crypto.unseal(
      scope,
      target.table,
      target.id,
      field,
      ciphertext
    )
    if (opened !== text) return false
  }
  return true
}

const upgradeRow = async (
  scope: Scope,
  crypto: RowCrypto,
  target: Target,
  signal: AbortSignal
): Promise<Outcome> => {
  let before: Row | undefined
  try {
    before = await target.find()
  } catch {
    return { kind: 'skipped', reason: 'read' }
  }
  if (!before) return { kind: 'gone' }
  if (before.enc_version !== 1) return { kind: 'current' }

  const plain = fieldsOf(before)
  let sealed: Sealed
  try {
    sealed = await sealRow(scope, crypto, target, plain)
    if (!(await opensTo(scope, crypto, target, sealed, plain))) {
      return { kind: 'skipped', reason: 'seal' }
    }
  } catch {
    return { kind: 'skipped', reason: 'seal' }
  }

  if (signal.aborted) return { kind: 'locked' }
  try {
    await target.put(before, sealed)
  } catch {
    return { kind: 'skipped', reason: 'write' }
  }

  try {
    const after = await target.find()
    if (
      after &&
      after.enc_version === CLIENT_ENC_VERSION &&
      target.pinned(after) === target.pinned(before) &&
      (await opensTo(
        scope,
        crypto,
        target,
        { name: after.name, value: after.value },
        plain
      ))
    ) {
      return { kind: 'upgraded' }
    }
  } catch {
    return { kind: 'skipped', reason: 'readback' }
  }
  return { kind: 'skipped', reason: 'readback' }
}

const categoryTarget = (
  api: MigrationApi,
  wire: WireCategory,
  label: string
): Target => ({
  table: 'categories',
  id: wire.id,
  label,
  find: async () => (await api.getCategories()).find((c) => c.id === wire.id),
  pinned: (row) => (row as WireCategory).color,
  put: (row, sealed) =>
    api.updateCategory({
      id: wire.id,
      name: sealed.name ?? '',
      color: (row as WireCategory).color,
      enc_version: CLIENT_ENC_VERSION,
    }),
})

const itemTarget = (
  api: MigrationApi,
  wire: WireItem,
  label: string
): Target => ({
  table: 'items',
  id: wire.id,
  label,
  find: async () => (await api.getItems()).find((i) => i.id === wire.id),
  pinned: (row) => String((row as WireItem).category_id),
  put: (row, sealed) =>
    api.updateItem({
      id: wire.id,
      name: sealed.name ?? '',
      category_id: (row as WireItem).category_id,
      enc_version: CLIENT_ENC_VERSION,
    }),
})

const recordTarget = (
  api: MigrationApi,
  itemId: number,
  wire: WireRecord,
  label: string
): Target => ({
  table: 'records',
  id: wire.id,
  label,
  find: async () =>
    (await api.getRecordsByItem(itemId)).records.find((r) => r.id === wire.id),
  pinned: () => '',
  put: (_row, sealed) =>
    api.updateRecord({
      id: wire.id,
      name: sealed.name ?? '',
      value: sealed.value ?? '',
      enc_version: CLIENT_ENC_VERSION,
    }),
})

export type RunMigration = {
  api: MigrationApi
  getScope: () => Scope | null
  onProgress: (summary: MigrationSummary) => void
  crypto?: RowCrypto
  signal?: AbortSignal
}

export const runMigration = async ({
  api,
  getScope,
  onProgress,
  crypto = realCrypto,
  signal = new AbortController().signal,
}: RunMigration): Promise<MigrationSummary> => {
  const summary: MigrationSummary = {
    upgraded: 0,
    current: 0,
    gone: 0,
    skipped: [],
    halted: false,
    locked: false,
  }

  const attempt = async (target: Target): Promise<boolean> => {
    const scope = signal.aborted ? null : getScope()
    if (!scope) {
      summary.locked = true
      return false
    }
    const outcome = await upgradeRow(scope, crypto, target, signal)
    if (outcome.kind === 'locked') {
      summary.locked = true
      return false
    }
    if (outcome.kind === 'skipped') {
      summary.skipped.push({
        table: target.table,
        id: target.id,
        label: target.label,
        reason: outcome.reason,
      })
      if (outcome.reason === 'readback') summary.halted = true
    } else {
      summary[outcome.kind] += 1
    }
    onProgress({ ...summary, skipped: [...summary.skipped] })
    return !summary.halted
  }

  const categories = (await api.getCategories()).filter(
    (c) => c.enc_version === 1
  )
  for (const wire of categories) {
    if (!(await attempt(categoryTarget(api, wire, wire.name)))) return summary
  }

  const v1Items = (await api.getItems()).filter((i) => i.enc_version === 1)
  for (const wire of v1Items) {
    if (!(await attempt(itemTarget(api, wire, wire.name)))) return summary
  }

  for (const listed of await api.getItems()) {
    let group: WireRecordsByItem
    try {
      group = await api.getRecordsByItem(listed.id)
    } catch {
      continue
    }
    const scope = signal.aborted ? null : getScope()
    if (!scope) {
      summary.locked = true
      return summary
    }
    const itemName = (await openItem(scope, group)).name
    for (const wire of group.records.filter((r) => r.enc_version === 1)) {
      const label = `${itemName} › ${wire.name}`
      if (!(await attempt(recordTarget(api, listed.id, wire, label))))
        return summary
    }
  }
  if (signal.aborted) summary.locked = true
  return summary
}
