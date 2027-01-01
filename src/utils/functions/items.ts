import { Item } from '@/@types/items'
import { GetItemsOrderBy, Route } from '@/utils/constants/enums'

type ItemListFilters = {
  searchPhrase?: string
  orderBy: GetItemsOrderBy
  categoryId?: number
}

const byName = (a: Item, b: Item) => a.name.localeCompare(b.name) || a.id - b.id

const compare: Record<GetItemsOrderBy, (a: Item, b: Item) => number> = {
  [GetItemsOrderBy.NAME_ASC]: byName,
  [GetItemsOrderBy.NAME_DESC]: (a, b) => byName(b, a),
  [GetItemsOrderBy.CREATED_AT_ASC]: (a, b) =>
    a.created_at.localeCompare(b.created_at) || a.id - b.id,
  [GetItemsOrderBy.CREATED_AT_DESC]: (a, b) =>
    b.created_at.localeCompare(a.created_at) || b.id - a.id,
}

export const viewItems = (
  items: Array<Item>,
  { searchPhrase, orderBy, categoryId }: ItemListFilters
): Array<Item> => {
  const phrase = searchPhrase?.toLowerCase()
  return items
    .filter(
      (i) =>
        (!categoryId || i.category_id === categoryId) &&
        (!phrase || (!i.unreadable && i.name.toLowerCase().includes(phrase)))
    )
    .sort(
      (a, b) =>
        Number(a.unreadable) - Number(b.unreadable) || compare[orderBy](a, b)
    )
}

export const itemPath = (id: number) => `${Route.ITEMS}/${btoa(String(id))}`

export const parseItemId = (param: string | undefined) => {
  try {
    const decoded = atob(param ?? '')
    return /^[1-9]\d*$/.test(decoded) ? Number(decoded) : undefined
  } catch {
    return undefined
  }
}
