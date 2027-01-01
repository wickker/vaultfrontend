import { readFileSync } from 'node:fs'
import { describe, expect, it } from 'vitest'
import { ZodType } from 'zod'
import { parse, ResponseError } from './parse'
import { WireCategoriesSchema, WireCategorySchema } from '@/@types/categories'
import { WireItemSchema, WireItemsSchema } from '@/@types/items'
import { KeyBundleSchema } from '@/@types/keys'
import { WireRecordSchema, WireRecordsByItemSchema } from '@/@types/records'
import {
  WireRecordTypeSchema,
  WireRecordTypesSchema,
} from '@/@types/recordTypes'
import { CategoryColor } from '@/utils/constants/enums'

const fixture = (name: string): unknown => {
  const json: unknown = JSON.parse(
    readFileSync(
      new URL(`../@types/fixtures/${name}.json`, import.meta.url),
      'utf8'
    )
  )
  return json
}

describe('wire schemas parse real API responses', () => {
  const cases: Array<[string, ZodType]> = [
    ['keys-created', KeyBundleSchema],
    ['keys-read', KeyBundleSchema],
    ['keys-password-updated', KeyBundleSchema],
    ['category-created', WireCategorySchema],
    ['category-updated', WireCategorySchema],
    ['categories-list', WireCategoriesSchema],
    ['item-created', WireItemSchema],
    ['item-updated', WireItemSchema],
    ['items-list', WireItemsSchema],
    ['record-created', WireRecordSchema],
    ['record-updated', WireRecordSchema],
    ['records-by-item', WireRecordsByItemSchema],
    ['record-type-created', WireRecordTypeSchema],
    ['record-type-updated', WireRecordTypeSchema],
    ['record-types-list', WireRecordTypesSchema],
  ]

  it.each(cases)('%s', (name, schema) => {
    expect(() => {
      parse(schema, fixture(name))
    }).not.toThrow()
  })

  it('keeps a category whose stored color is outside the palette, shown as the default color', () => {
    const stored = fixture('category-off-palette-created')
    expect(stored).toMatchObject({ color: '#fff' })
    expect(parse(WireCategorySchema, stored)).toMatchObject({
      color: CategoryColor.YELLOW,
    })
  })

  it('does not fail a whole category list for one off-palette color', () => {
    const list = parse(WireCategoriesSchema, [
      fixture('category-created'),
      fixture('category-off-palette-created'),
    ])
    expect(list.map((c) => c.color)).toEqual([
      CategoryColor.YELLOW,
      CategoryColor.YELLOW,
    ])
  })
})

describe('parse', () => {
  it('throws a ResponseError with a readable message when a response has the wrong shape', () => {
    const wrong = {
      ...WireItemSchema.parse(fixture('item-created')),
      category_id: 'x',
    }
    expect(() => parse(WireItemSchema, wrong)).toThrow(ResponseError)
    expect(() => parse(WireItemSchema, wrong)).toThrow(
      'The server sent a response Vault could not read. Reload the app.'
    )
  })

  it('rejects an HTML body served in place of JSON', () => {
    expect(() => parse(WireItemsSchema, '<html></html>')).toThrow(ResponseError)
  })
})
