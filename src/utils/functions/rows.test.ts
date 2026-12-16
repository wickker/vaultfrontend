import { beforeAll, describe, expect, it } from 'vitest'
import {
  BindError,
  Scope,
  createThenBind,
  openCategory,
  openItem,
  openRecord,
  openRecordsByItem,
  sealField,
} from './rows'
import { DEFAULT_KDF_PARAMS, RowId, createKeyBundle } from '@/crypto'

let scope: Scope
let other: Scope

beforeAll(async () => {
  const params = { ...DEFAULT_KDF_PARAMS, memory_kib: 7168 }
  scope = {
    key: (await createKeyBundle('pw-one', params)).vaultKey,
    userId: 'user_1',
  }
  other = {
    key: (await createKeyBundle('pw-two', params)).vaultKey,
    userId: 'user_1',
  }
})

const wireItem = async (id: number, name: string, rowId: RowId = id) => ({
  id,
  name: await sealField(scope, 'items', rowId, 'name', name),
  category_id: 3,
  created_at: '2026-12-03T00:00:00Z',
  enc_version: 2 as const,
})

describe('opening rows', () => {
  it('decrypts a version 2 item bound to its own id', async () => {
    const item = await openItem(scope, await wireItem(7, 'Bank'))
    expect(item).toMatchObject({ name: 'Bank', unreadable: false })
  })

  it('marks a version 1 row, whose name is plaintext, unreadable instead of throwing', async () => {
    const v1 = {
      id: 1,
      category_id: 1,
      created_at: 'x',
      enc_version: 1 as const,
    }
    for (const name of ['plain', 'abcd', 'Work Email', 'a'.repeat(64)]) {
      expect(await openItem(scope, { ...v1, name })).toMatchObject({
        name: '',
        unreadable: true,
      })
    }
    expect(
      await openRecord(scope, {
        id: 1,
        name: 'Username',
        value: 'hunter2',
        enc_version: 1 as const,
      })
    ).toMatchObject({ unreadable: true })
  })

  it('marks a row sealed as pending unreadable instead of throwing', async () => {
    const pending = await wireItem(7, 'Bank', 'pending')
    expect(await openItem(scope, pending)).toMatchObject({
      name: '',
      unreadable: true,
    })
  })

  it('marks a row moved to another id, another key and garbage unreadable', async () => {
    const moved = await wireItem(7, 'Bank')
    expect((await openItem(scope, { ...moved, id: 8 })).unreadable).toBe(true)
    expect((await openItem(other, moved)).unreadable).toBe(true)
    expect(
      (await openItem(scope, { ...moved, name: 'not base64!' })).unreadable
    ).toBe(true)
  })

  it('opens categories and records, and a record with one bad field is unreadable', async () => {
    const category = await openCategory(scope, {
      id: 2,
      color: '#584566',
      name: await sealField(scope, 'categories', 2, 'name', 'Work'),
      enc_version: 2,
    })
    expect(category).toMatchObject({ name: 'Work', unreadable: false })
    const good = {
      id: 5,
      name: await sealField(scope, 'records', 5, 'name', 'Password'),
      value: await sealField(scope, 'records', 5, 'value', 'hunter2'),
      enc_version: 2 as const,
    }
    expect(await openRecord(scope, good)).toMatchObject({
      name: 'Password',
      value: 'hunter2',
    })
    const bad = {
      ...good,
      value: await sealField(scope, 'records', 6, 'value', 'x'),
    }
    expect(await openRecord(scope, bad)).toEqual({ id: 5, unreadable: true })
  })

  it('keeps a record whose decrypted name is outside RecordType, as a Secret', async () => {
    const odd = {
      id: 5,
      name: await sealField(scope, 'records', 5, 'name', 'Gym locker'),
      value: await sealField(scope, 'records', 5, 'value', '4321'),
      enc_version: 2 as const,
    }
    expect(await openRecord(scope, odd)).toEqual({
      id: 5,
      name: 'Secret',
      value: '4321',
      unreadable: false,
    })
  })

  it('sorts an item and its records by decrypted name, unreadable last', async () => {
    const rec = async (id: number, name: string) => ({
      id,
      name: await sealField(scope, 'records', id, 'name', name),
      value: await sealField(scope, 'records', id, 'value', 'v'),
      enc_version: 2 as const,
    })
    const res = await openRecordsByItem(scope, {
      ...(await wireItem(9, 'Mail')),
      records: [
        { ...(await rec(1, 'Username')), value: 'junk' },
        await rec(2, 'Pin'),
        await rec(3, 'Email'),
      ],
    })
    expect(res.name).toBe('Mail')
    expect(res.records.map((r) => (r.unreadable ? null : r.name))).toEqual([
      'Email',
      'Pin',
      null,
    ])
  })
})

describe('createThenBind', () => {
  it('returns the bound row', async () => {
    const out = await createThenBind(
      () => Promise.resolve({ id: 4 }),
      (id) => Promise.resolve({ id: id * 10 })
    )
    expect(out).toEqual({ id: 40 })
  })

  it('reports a failed second step as BindError without the cause', async () => {
    const run = createThenBind(
      () => Promise.resolve({ id: 4 }),
      () => Promise.reject(new Error('secret-value'))
    )
    await expect(run).rejects.toBeInstanceOf(BindError)
    await expect(run).rejects.not.toThrow(/secret-value/)
  })

  it('does not bind when the first step fails', async () => {
    let bound = false
    await expect(
      createThenBind(
        () => Promise.reject(new Error('boom')),
        () => {
          bound = true
          return Promise.resolve({ id: 1 })
        }
      )
    ).rejects.toThrow('boom')
    expect(bound).toBe(false)
  })
})
