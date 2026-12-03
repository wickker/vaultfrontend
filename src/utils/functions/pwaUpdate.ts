const HOUR_SECONDS = 3600

export const parseUpdateCheckSeconds = (raw: unknown) => {
  const n = Number(raw)
  return Number.isInteger(n) && n > 0 ? n : HOUR_SECONDS
}

export type UpdateEnv = {
  doc: {
    visibilityState: string
    addEventListener(type: string, fn: () => void, capture?: boolean): void
  }
  setInterval: (fn: () => void, ms: number) => unknown
  hasTypedInput: () => boolean
}

export const domHasTypedInput = () =>
  [
    ...document.querySelectorAll<HTMLInputElement | HTMLTextAreaElement>(
      'textarea, input:not([type=hidden], [type=checkbox], [type=radio])'
    ),
  ].some((el) => el.value !== '')

export const browserUpdateEnv = (): UpdateEnv => ({
  doc: document,
  setInterval: (fn, ms) => window.setInterval(fn, ms),
  hasTypedInput: domHasTypedInput,
})

export const createUpdateScheduler = (
  applyUpdate: () => void,
  checkSeconds: number,
  env: UpdateEnv
) => {
  const { doc } = env
  const isVisible = () => doc.visibilityState === 'visible'
  let waiting = false
  let untouched = isVisible()

  const applyIfSafe = () => {
    if (waiting && isVisible() && !env.hasTypedInput()) applyUpdate()
  }

  const touch = () => {
    untouched = false
  }
  doc.addEventListener('keydown', touch, true)
  doc.addEventListener('pointerdown', touch, true)

  return {
    onNeedRefresh: () => {
      waiting = true
      if (untouched) applyIfSafe()
    },
    onRegistered: (registration: { update: () => Promise<unknown> }) => {
      const check = () => void registration.update().catch(() => undefined)
      env.setInterval(check, checkSeconds * 1000)
      doc.addEventListener('visibilitychange', () => {
        if (!isVisible()) return
        untouched = true
        check()
        applyIfSafe()
      })
    },
  }
}
