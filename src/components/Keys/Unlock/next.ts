import { Route } from '@/utils/constants/enums'

const KEY_ROUTES: Array<string> = [Route.SETUP, Route.UNLOCK]

export const safeNext = (raw: string | null): string => {
  if (!raw || !raw.startsWith('/') || raw.startsWith('//'))
    return Route.DASHBOARD
  if (raw.includes('\\')) return Route.DASHBOARD
  const path = raw.split(/[?#]/)[0]
  return KEY_ROUTES.includes(path) ? Route.DASHBOARD : raw
}

export const unlockPath = (next: string): string =>
  next === Route.DASHBOARD
    ? Route.UNLOCK
    : `${Route.UNLOCK}?next=${encodeURIComponent(next)}`
