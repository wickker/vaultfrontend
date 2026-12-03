import { beforeAll, describe, expect, it } from 'vitest'
import {
  MigrationApi,
  MigrationSummary,
  RowCrypto,
  runMigration,
} from './migration'
import {
  Scope,
  openCategory,
  openItem,
  openRecord,
  sealField,
  unsealField,
} from './rows'
import { DEFAULT_KDF_PARAMS, createKeyBundle } from '@/crypto'

let scope: Scope

beforeAll(async () => {
  const params = { ...DEFAULT_KDF_PARAMS, memory_kib: 7168 }
  scope = {
    key: (await createKeyBundle('pw-one', params)).vaultKey,
    userId: 'user_1',
  }
})

type Cat = { id: number; name: string; color: string; enc_version: 1 | 2 }
type Item = {
  id: number
  name: string
  category_id: number
  created_at: string
  enc_version: 1 | 2
}
type Rec = {
  id: number
  item_id: number
  name: string
  value: string
  enc_version: 1 | 2
}

const makeStore = () => ({
  categories: [
    { id: 1, name: 'Default', color: '#F4C578', enc_version: 1 },
    { id: 2, name: 'Work', color: '#BF5268', enc_version: 1 },
  ] as Array<Cat>,
  items: [
    {
      id: 10,
      name: 'Bank',
      category_id: 1,
      created_at: 'x',
      enc_version: 1,
    },
    {
      id: 11,
      name: 'Mail',
      category_id: 2,
      created_at: 'x',
      enc_version: 1,
    },
  ] as Array<Item>,
  records: [
    { id: 100, item_id: 10, name: 'PIN', value: '1234', enc_version: 1 },
    { id: 101, item_id: 10, name: 'Card', value: '4111', enc_version: 1 },
    {
      id: 102,
      item_id: 11,
      name: 'Password',
      value: 'hunter2',
      enc_version: 1,
    },
  ] as Array<Rec>,
})

type Store = ReturnType<typeof makeStore>

const fakeApi = (store: Store, puts: Array<string> = []): MigrationApi => ({
  getCategories: async () => store.categories.map((c) => ({ ...c })),
  getItems: async () => store.items.map((i) => ({ ...i })),
  getRecordsByItem: async (itemId) => {
    const item = store.items.find((i) => i.id === itemId)
    if (!item) throw new Error('404')
    return {
      ...item,
      records: store.records
        .filter((r) => r.item_id === itemId)
        .map((r) => ({
          id: r.id,
          name: r.name,
          value: r.value,
          enc_version: r.enc_version,
        })),
    }
  },
  updateCategory: async (r) => {
    puts.push(`categories/${r.id}`)
    const row = store.categories.find((c) => c.id === r.id)!
    Object.assign(row, { name: r.name, enc_version: r.enc_version })
  },
  updateItem: async (r) => {
    puts.push(`items/${r.id}`)
    const row = store.items.find((i) => i.id === r.id)!
    Object.assign(row, { name: r.name, enc_version: r.enc_version })
  },
  updateRecord: async (r) => {
    puts.push(`records/${r.id}`)
    const row = store.records.find((x) => x.id === r.id)!
    Object.assign(row, {
      name: r.name,
      value: r.value,
      enc_version: r.enc_version,
    })
  },
})

const run = (
  api: MigrationApi,
  extra: Partial<Parameters<typeof runMigration>[0]> = {}
) =>
  runMigration({
    api,
    getScope: () => scope,
    onProgress: () => {},
    ...extra,
  })

const expectReadable = async (store: Store) => {
  expect(
    await Promise.all(store.categories.map((c) => openCategory(scope, c)))
  ).toMatchObject([
    { name: 'Default', unreadable: false },
    { name: 'Work', unreadable: false },
  ])
  expect(
    await Promise.all(store.items.map((i) => openItem(scope, i)))
  ).toMatchObject([
    { name: 'Bank', category_id: 1 },
    { name: 'Mail', category_id: 2 },
  ])
  expect(
    await Promise.all(store.records.map((r) => openRecord(scope, r)))
  ).toMatchObject([
    { name: 'PIN', value: '1234' },
    { name: 'Card', value: '4111' },
    { name: 'Password', value: 'hunter2' },
  ])
}

describe('runMigration', () => {
  it('moves every category, item and record to version 2 with the same values', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const summary = await run(fakeApi(store, puts))
    expect(summary).toMatchObject({ upgraded: 7, skipped: [], halted: false })
    expect(puts).toHaveLength(7)
    for (const row of [...store.categories, ...store.items, ...store.records]) {
      expect(row.enc_version).toBe(2)
    }
    await expectReadable(store)
    expect(store.items.map((i) => i.category_id)).toEqual([1, 2])
    expect(store.categories.map((c) => c.color)).toEqual(['#F4C578', '#BF5268'])
  })

  it('reports progress after every row', async () => {
    const seen: Array<number> = []
    await run(fakeApi(makeStore()), {
      onProgress: (s: MigrationSummary) => seen.push(s.upgraded),
    })
    expect(seen).toEqual([1, 2, 3, 4, 5, 6, 7])
  })

  it('skips a row that another tab already made version 2, without writing it', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const api = fakeApi(store, puts)
    const getRecordsByItem = api.getRecordsByItem
    api.getRecordsByItem = async (itemId) => {
      const wire = await getRecordsByItem(itemId)
      const other = store.records.find((r) => r.id === 101)!
      if (itemId === 10 && other.enc_version === 1) {
        other.name = await sealField(scope, 'records', 101, 'name', 'Card')
        other.value = await sealField(scope, 'records', 101, 'value', '4111')
        other.enc_version = 2
      }
      return wire
    }
    const summary = await run(api)
    expect(puts).not.toContain('records/101')
    expect(summary).toMatchObject({ upgraded: 6, current: 1, skipped: [] })
    await expectReadable(store)
  })

  it('does not write a row whose sealed result fails the local compare, and lists it', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const crypto: RowCrypto = {
      seal: sealField,
      unseal: async (s, table, id, field, sealed) =>
        id === 100 && table === 'records' && field === 'value'
          ? 'not-what-was-sealed'
          : unsealField(s, table, id, field, sealed),
    }
    const summary = await run(fakeApi(store, puts), { crypto })
    expect(puts).not.toContain('records/100')
    expect(store.records[0]).toMatchObject({
      enc_version: 1,
      name: 'PIN',
      value: '1234',
    })
    expect(summary.skipped).toEqual([
      { table: 'records', id: 100, label: 'Bank › PIN', reason: 'seal' },
    ])
    expect(summary).toMatchObject({ upgraded: 6, halted: false })
  })

  it('lists a row whose write fails and keeps going', async () => {
    const store = makeStore()
    const api = fakeApi(store)
    const updateRecord = api.updateRecord
    api.updateRecord = async (r) => {
      if (r.id === 102) throw new Error('500')
      return updateRecord(r)
    }
    const summary = await run(api)
    expect(summary.skipped).toEqual([
      { table: 'records', id: 102, label: 'Mail › Password', reason: 'write' },
    ])
    expect(store.records[2].enc_version).toBe(1)
    expect(summary.upgraded).toBe(6)
  })

  it('stops at the first row that reads back wrong, and writes nothing after it', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const api = fakeApi(store, puts)
    const updateItem = api.updateItem
    api.updateItem = async (r) => {
      await updateItem(r)
      store.items.find((i) => i.id === r.id)!.name = 'AAAA'
    }
    const summary = await run(api)
    expect(summary.halted).toBe(true)
    expect(summary.skipped).toEqual([
      { table: 'items', id: 10, label: 'Bank', reason: 'readback' },
    ])
    expect(puts).toEqual(['categories/1', 'categories/2', 'items/10'])
  })

  it('treats a changed category on the item as a failed read back', async () => {
    const store = makeStore()
    const api = fakeApi(store)
    const updateItem = api.updateItem
    api.updateItem = async (r) => {
      await updateItem(r)
      store.items.find((i) => i.id === r.id)!.category_id = 99
    }
    expect((await run(api)).skipped[0]).toMatchObject({
      table: 'items',
      reason: 'readback',
    })
  })

  it('resumes after a stop: nothing is written twice and nothing changes', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const api = fakeApi(store, puts)
    let allowed = 6
    const first = await run(api, {
      getScope: () => (allowed-- > 0 ? scope : null),
    })
    expect(first).toMatchObject({ upgraded: 5, locked: true })
    expect(store.records.map((r) => r.enc_version)).toEqual([2, 1, 1])

    const second = await run(api)
    expect(second).toMatchObject({ upgraded: 2, current: 0, skipped: [] })
    expect(new Set(puts).size).toBe(7)
    expect(puts).toHaveLength(7)
    await expectReadable(store)

    const third = await run(api)
    expect(third).toMatchObject({ upgraded: 0, skipped: [] })
    expect(puts).toHaveLength(7)
  })

  it('writes nothing more once the run is aborted between rows', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const api = fakeApi(store, puts)
    const controller = new AbortController()
    const updateCategory = api.updateCategory
    api.updateCategory = async (r) => {
      await updateCategory(r)
      if (puts.length === 2) controller.abort()
    }
    const summary = await run(api, { signal: controller.signal })
    expect(puts).toEqual(['categories/1', 'categories/2'])
    expect(summary).toMatchObject({ upgraded: 2, locked: true, halted: false })
  })

  it('writes nothing for a row that is still sealing when the run is aborted', async () => {
    const store = makeStore()
    const puts: Array<string> = []
    const controller = new AbortController()
    let sealed = 0
    const crypto: RowCrypto = {
      seal: async (...args) => {
        if (++sealed === 5) controller.abort()
        return sealField(...args)
      },
      unseal: unsealField,
    }
    const summary = await run(fakeApi(store, puts), {
      crypto,
      signal: controller.signal,
    })
    expect(puts).toEqual([
      'categories/1',
      'categories/2',
      'items/10',
      'items/11',
    ])
    expect(summary.locked).toBe(true)
    await run(fakeApi(store, puts))
    expect(new Set(puts).size).toBe(7)
    await expectReadable(store)
  })

  it('does not start when the signal is already aborted', async () => {
    const puts: Array<string> = []
    const summary = await run(fakeApi(makeStore(), puts), {
      signal: AbortSignal.abort(),
    })
    expect(puts).toEqual([])
    expect(summary.locked).toBe(true)
  })

  it('does nothing when every row is already version 2', async () => {
    const store = makeStore()
    await run(fakeApi(store))
    const puts: Array<string> = []
    const summary = await run(fakeApi(store, puts))
    expect(summary).toMatchObject({ upgraded: 0, skipped: [] })
    expect(puts).toEqual([])
  })
})
