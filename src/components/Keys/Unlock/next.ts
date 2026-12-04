import { Route } from '@/utils/constants/enums'

const KEY_ROUTES: Array<string> = [
  Route.SETUP,
  Route.UNLOCK,
  Route.RECOVER,
  Route.MIGRATE,
]

export const safeNext = (raw: string | null): string => {
  if (!raw || !raw.startsWith('/') || raw.startsWith('//'))
    return Route.DASHBOARD
  const unsafeChar = (c: string) =>
    c === '\\' || c.charCodeAt(0) < 0x20 || c.charCodeAt(0) === 0x7f
  if ([...raw].some(unsafeChar)) return Route.DASHBOARD
  const path = raw.split(/[?#]/)[0]
  return KEY_ROUTES.includes(path) ? Route.DASHBOARD : raw
}

const pathWithNext = (route: Route, next: string): string =>
  next === Route.DASHBOARD ? route : `${route}?next=${encodeURIComponent(next)}`

export const unlockPath = (next: string): string =>
  pathWithNext(Route.UNLOCK, next)

export const migratePath = (next: string): string =>
  pathWithNext(Route.MIGRATE, next)

export const recoverPath = (next: string): string =>
  pathWithNext(Route.RECOVER, next)
