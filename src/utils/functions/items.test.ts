import { describe, expect, it } from 'vitest'
import { viewItems } from './items'
import { Item } from '@/@types/items'
import { GetItemsOrderBy } from '@/utils/constants/enums'

const item = (id: number, name: string, over: Partial<Item> = {}): Item => ({
  id,
  name,
  category_id: 1,
  created_at: `2026-12-0${id}T00:00:00Z`,
  unreadable: false,
  ...over,
})

const items = [
  item(1, 'beta'),
  item(2, 'Alpha', { category_id: 2 }),
  item(3, '', { unreadable: true }),
  item(4, 'gamma Beta'),
]
const names = (v: Array<Item>) => v.map((i) => i.id)

describe('viewItems', () => {
  it('sorts by name both ways with unreadable rows last', () => {
    const asc = viewItems(items, { orderBy: GetItemsOrderBy.NAME_ASC })
    expect(names(asc)).toEqual([2, 1, 4, 3])
    const desc = viewItems(items, { orderBy: GetItemsOrderBy.NAME_DESC })
    expect(names(desc)).toEqual([4, 1, 2, 3])
  })

  it('sorts by created date', () => {
    expect(
      names(viewItems(items, { orderBy: GetItemsOrderBy.CREATED_AT_DESC }))
    ).toEqual([4, 2, 1, 3])
  })

  it('searches case-insensitively on the decrypted name', () => {
    expect(
      names(
        viewItems(items, {
          orderBy: GetItemsOrderBy.NAME_ASC,
          searchPhrase: 'BETA',
        })
      )
    ).toEqual([1, 4])
  })

  it('filters by category', () => {
    expect(
      names(
        viewItems(items, { orderBy: GetItemsOrderBy.NAME_ASC, categoryId: 2 })
      )
    ).toEqual([2])
  })

  it('does not mutate its input', () => {
    const copy = [...items]
    viewItems(items, { orderBy: GetItemsOrderBy.NAME_DESC })
    expect(items).toEqual(copy)
  })
})
