import { CategoryColor } from '@/utils/constants/enums'

export const DEFAULT_CATEGORY = {
  name: 'Default',
  color: CategoryColor.YELLOW,
}

let inFlight: Promise<boolean> | null = null

export const ensureDefaultCategory = (
  countCategories: () => Promise<number>,
  createDefault: () => Promise<unknown>
): Promise<boolean> => {
  inFlight ??= (async () => {
    if ((await countCategories()) > 0) return false
    await createDefault()
    return true
  })().finally(() => {
    inFlight = null
  })
  return inFlight
}
