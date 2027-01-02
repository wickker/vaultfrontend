import axios, { InternalAxiosRequestConfig } from 'axios'
import { beforeAll, describe, expect, it } from 'vitest'
import { z } from 'zod'
import {
  BindError,
  EncryptionScope,
  createThenBind,
  openCategory,
  openItem,
  openRecord,
  openRecordsByItem,
  sealField,
  sealRecord,
} from './rows'
import {
  DEFAULT_KDF_PARAMS,
  RowId,
  createKeyBundle,
  decryptField,
} from '@/crypto'
import { isValueHidden, recordTypeLabel } from '@/utils/functions/recordTypes'

const sent: InternalAxiosRequestConfig[] = []
axios.defaults.adapter = (config) => {
  sent.push(config)
  return Promise.resolve({
    data: {
      id: 5,
      name: 'n',
      value: 'v',
      enc_version: 2,
      record_type: null,
    },
    status: 200,
    statusText: 'OK',
    headers: {},
    config,
  })
}
const { default: vaultApi } = await import('@/services')

let encryptionScope: EncryptionScope
let otherEncryptionScope: EncryptionScope

beforeAll(async () => {
  const params = { ...DEFAULT_KDF_PARAMS, memory_kib: 7168 }
  encryptionScope = {
    key: (await createKeyBundle('pw-one', params)).vaultKey,
    userId: 'user_1',
  }
  otherEncryptionScope = {
    key: (await createKeyBundle('pw-two', params)).vaultKey,
    userId: 'user_1',
  }
})

const wireItem = async (id: number, name: string, rowId: RowId = id) => ({
  id,
  name: await sealField(encryptionScope, 'items', rowId, 'name', name),
  category_id: 3,
  created_at: '2026-12-03T00:00:00Z',
  enc_version: 2 as const,
  record_type: null,
})

describe('opening rows', () => {
  it('decrypts a version 2 item bound to its own id', async () => {
    const item = await openItem(encryptionScope, await wireItem(7, 'Bank'))
    expect(item).toMatchObject({ name: 'Bank', unreadable: false })
  })

  it('marks a version 1 row, whose name is plaintext, unreadable instead of throwing', async () => {
    const v1 = {
      id: 1,
      category_id: 1,
      created_at: 'x',
      enc_version: 1 as const,
      record_type: null,
    }
    for (const name of ['plain', 'abcd', 'Work Email', 'a'.repeat(64)]) {
      expect(await openItem(encryptionScope, { ...v1, name })).toMatchObject({
        name: '',
        unreadable: true,
      })
    }
    expect(
      await openRecord(encryptionScope, {
        id: 1,
        name: 'Username',
        value: 'hunter2',
        enc_version: 1 as const,
        record_type: null,
      })
    ).toMatchObject({ unreadable: true })
  })

  it('marks a row sealed as pending unreadable instead of throwing', async () => {
    const pending = await wireItem(7, 'Bank', 'pending')
    expect(await openItem(encryptionScope, pending)).toMatchObject({
      name: '',
      unreadable: true,
    })
  })

  it('marks a row moved to another id, another key and garbage unreadable', async () => {
    const moved = await wireItem(7, 'Bank')
    expect(
      (await openItem(encryptionScope, { ...moved, id: 8 })).unreadable
    ).toBe(true)
    expect((await openItem(otherEncryptionScope, moved)).unreadable).toBe(true)
    expect(
      (await openItem(encryptionScope, { ...moved, name: 'not base64!' }))
        .unreadable
    ).toBe(true)
  })

  it('opens categories and records, and a record with one bad field is unreadable', async () => {
    const category = await openCategory(encryptionScope, {
      id: 2,
      color: '#584566',
      name: await sealField(encryptionScope, 'categories', 2, 'name', 'Work'),
      enc_version: 2,
    })
    expect(category).toMatchObject({ name: 'Work', unreadable: false })
    const good = {
      id: 5,
      name: await sealField(encryptionScope, 'records', 5, 'name', 'Password'),
      value: await sealField(encryptionScope, 'records', 5, 'value', 'hunter2'),
      enc_version: 2 as const,
      record_type: null,
    }
    expect(await openRecord(encryptionScope, good)).toMatchObject({
      type: { kind: 'builtin', name: 'Password' },
      value: 'hunter2',
    })
    const bad = {
      ...good,
      value: await sealField(encryptionScope, 'records', 6, 'value', 'x'),
    }
    expect(await openRecord(encryptionScope, bad)).toEqual({
      id: 5,
      unreadable: true,
    })
  })

  it('keeps a record whose decrypted name is outside RecordType, as a Secret', async () => {
    const odd = {
      id: 5,
      name: await sealField(
        encryptionScope,
        'records',
        5,
        'name',
        'Gym locker'
      ),
      value: await sealField(encryptionScope, 'records', 5, 'value', '4321'),
      enc_version: 2 as const,
      record_type: null,
    }
    expect(await openRecord(encryptionScope, odd)).toEqual({
      id: 5,
      type: { kind: 'builtin', name: 'Secret' },
      value: '4321',
      unreadable: false,
    })
  })

  it('sorts an item and its records by decrypted name, unreadable last', async () => {
    const rec = async (id: number, name: string) => ({
      id,
      name: await sealField(encryptionScope, 'records', id, 'name', name),
      value: await sealField(encryptionScope, 'records', id, 'value', 'v'),
      enc_version: 2 as const,
      record_type: null,
    })
    const res = await openRecordsByItem(encryptionScope, {
      ...(await wireItem(9, 'Mail')),
      records: [
        { ...(await rec(1, 'Username')), value: 'junk' },
        await rec(2, 'Pin'),
        await rec(3, 'Email'),
      ],
    })
    expect(res.name).toBe('Mail')
    expect(
      res.records.map((r) => (r.unreadable ? null : recordTypeLabel(r.type)))
    ).toEqual(['Email', 'Pin', null])
  })
})

const wireTypedRecord = async (
  id: number,
  typeName: string,
  isHidden: boolean,
  typeRowId: RowId = 30
) => ({
  id,
  name: await sealField(encryptionScope, 'records', id, 'name', 'Pin'),
  value: await sealField(encryptionScope, 'records', id, 'value', 'S1234567'),
  enc_version: 2 as const,
  record_type: {
    id: 30,
    name: await sealField(
      encryptionScope,
      'record_types',
      typeRowId,
      'name',
      typeName
    ),
    is_hidden: isHidden,
    enc_version: 2 as const,
  },
})

const opened = async (wire: Awaited<ReturnType<typeof wireTypedRecord>>) => {
  const record = await openRecord(encryptionScope, wire)
  if (record.unreadable) throw new Error('the record did not open')
  return {
    label: recordTypeLabel(record.type),
    hidden: isValueHidden(record.type),
    value: record.value,
  }
}

describe('opening a record with a type you named', () => {
  it('hides the value of a hidden type and names it', async () => {
    const wire = await wireTypedRecord(5, 'Membership Number', true)
    expect(await opened(wire)).toEqual({
      label: 'Membership Number',
      hidden: true,
      value: 'S1234567',
    })
  })

  it('shows the value of a shown type, whatever the record name says', async () => {
    const wire = await wireTypedRecord(5, 'Renewal Date', false)
    expect(await opened(wire)).toMatchObject({
      label: 'Renewal Date',
      hidden: false,
    })
  })

  // The API sends a deleted type like any other, so the record keeps its name.
  it('keeps the name and hide setting of a deleted type', async () => {
    const wire = await wireTypedRecord(5, 'Old Card', true)
    expect(await opened(wire)).toMatchObject({
      label: 'Old Card',
      hidden: true,
    })
  })

  // A failed second save leaves the record's own fields sealed for no row.
  it('keeps your type on a record that will not decrypt', async () => {
    const wire = await wireTypedRecord(5, 'Membership Number', true)
    const pending = await sealField(
      encryptionScope,
      'records',
      'pending',
      'value',
      'S1234567'
    )
    expect(
      await openRecord(encryptionScope, { ...wire, value: pending })
    ).toEqual({
      id: 5,
      unreadable: true,
      type: {
        kind: 'custom',
        id: 30,
        isHidden: true,
        unreadable: false,
        name: 'Membership Number',
      },
    })
  })

  it('hides the value when the type will not decrypt, even one set to show', async () => {
    const wire = await wireTypedRecord(5, 'Renewal Date', false, 'pending')
    expect(await opened(wire)).toEqual({
      label: "Couldn't decrypt",
      hidden: true,
      value: 'S1234567',
    })
  })
})

describe('updating a record', () => {
  const put = async (type: Parameters<typeof sealRecord>[2]['type']) => {
    sent.length = 0
    await vaultApi.updateRecord({
      id: 5,
      ...(await sealRecord(encryptionScope, 5, { type, value: 'v' })),
    })
    const data: unknown = sent[0]?.data
    if (typeof data !== 'string') throw new Error('no PUT body')
    const json: unknown = JSON.parse(data)
    const body = z
      .object({ name: z.string(), record_type_id: z.number().nullable() })
      .parse(json)
    const name = await decryptField(encryptionScope.key, body.name, {
      userId: encryptionScope.userId,
      table: 'records',
      rowId: 5,
      field: 'name',
      encVersion: 2,
    })
    return { name, record_type_id: body.record_type_id }
  }

  it('sends the id of your type and seals Pin as the name', async () => {
    expect(await put({ kind: 'custom', id: 30 })).toEqual({
      name: 'Pin',
      record_type_id: 30,
    })
  })

  it('sends null for a built-in type', async () => {
    expect(await put({ kind: 'builtin', name: 'Email' })).toEqual({
      name: 'Email',
      record_type_id: null,
    })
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
