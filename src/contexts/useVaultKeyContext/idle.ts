export const DEFAULT_AUTO_LOCK_SECONDS = 900

const ACTIVITY_EVENTS = [
  'pointerdown',
  'pointermove',
  'keydown',
  'wheel',
  'touchstart',
  'scroll',
] as const

export const parseAutoLockSeconds = (raw: unknown): number => {
  const seconds = Number(raw)
  return Number.isFinite(seconds) && seconds > 0
    ? seconds
    : DEFAULT_AUTO_LOCK_SECONDS
}

export const describeIdle = (seconds: number): string => {
  if (seconds % 60 !== 0)
    return `${seconds} ${seconds === 1 ? 'second' : 'seconds'}`
  const minutes = seconds / 60
  return `${minutes} ${minutes === 1 ? 'minute' : 'minutes'}`
}

type ActivityTarget = Pick<
  EventTarget,
  'addEventListener' | 'removeEventListener'
>

export const watchIdle = (
  target: ActivityTarget,
  seconds: number,
  onIdle: () => void
): (() => void) => {
  const limit = seconds * 1000
  let lastActive = Date.now()
  let timer: ReturnType<typeof setTimeout>

  const check = () => {
    const left = limit - (Date.now() - lastActive)
    if (left <= 0) onIdle()
    else timer = setTimeout(check, left)
  }
  const touch = () => {
    lastActive = Date.now()
  }

  ACTIVITY_EVENTS.forEach((e) =>
    target.addEventListener(e, touch, { passive: true })
  )
  timer = setTimeout(check, limit)

  return () => {
    clearTimeout(timer)
    ACTIVITY_EVENTS.forEach((e) => target.removeEventListener(e, touch))
  }
}
