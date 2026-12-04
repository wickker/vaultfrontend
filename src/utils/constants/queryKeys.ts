export const QUERY_KEYS = {
  GET_CATEGORIES: ['categories'] as const,
  GET_ITEMS: ['items'] as const,
  GET_KEYS: (userId: string | null | undefined) => ['keys', userId] as const,
  GET_MIGRATION_STATUS: (userId: string | null | undefined) =>
    ['migration', 'status', userId] as const,
  MIGRATION_HANDLED: (userId: string | null | undefined) =>
    ['migration', 'handled', userId] as const,
  GET_RECORDS: (itemId: number) => ['records', itemId] as const,
} as const

export const KEYS_QUERY_ROOT = 'keys'
