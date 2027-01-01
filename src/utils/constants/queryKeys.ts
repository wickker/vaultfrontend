import { queryOptions } from '@tanstack/react-query'
import { Category } from '@/@types/categories'
import { Item } from '@/@types/items'
import { StoredKeyBundle } from '@/@types/keys'
import { GetRecordsByItemResponse } from '@/@types/records'
import { ListedRecordType } from '@/@types/recordTypes'

// queryOptions tags each key with its data type, so getQueryData and
// setQueryData on it are typed.
export const QUERY_KEYS = {
  GET_CATEGORIES: queryOptions<Array<Category>>({ queryKey: ['categories'] })
    .queryKey,
  GET_ITEMS: queryOptions<Array<Item>>({ queryKey: ['items'] }).queryKey,
  GET_KEYS: (userId: string | null | undefined) =>
    queryOptions<StoredKeyBundle | null>({ queryKey: ['keys', userId] })
      .queryKey,
  GET_RECORD_TYPES: queryOptions<Array<ListedRecordType>>({
    queryKey: ['record-types'],
  }).queryKey,
  GET_RECORDS: (itemId: number) =>
    queryOptions<GetRecordsByItemResponse>({ queryKey: ['records', itemId] })
      .queryKey,
} as const

export const MUTATION_KEYS = {
  CREATE_RECORD_TYPE: ['create-record-type'],
} as const

export const KEYS_QUERY_ROOT = 'keys'
