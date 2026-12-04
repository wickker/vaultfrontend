import { CategoryColor } from '@/utils/constants/enums'

export const DEFAULT_CATEGORY = {
  name: 'Default',
  color: CategoryColor.YELLOW,
}

const inFlight = new Map<string, Promise<boolean>>()

export const ensureDefaultCategory = (
  userId: string,
  countCategories: () => Promise<number>,
  createDefault: () => Promise<unknown>
): Promise<boolean> => {
  const running = inFlight.get(userId)
  if (running) return running
  const next = (async () => {
    if ((await countCategories()) > 0) return false
    await createDefault()
    return true
  })().finally(() => inFlight.delete(userId))
  inFlight.set(userId, next)
  return next
}
