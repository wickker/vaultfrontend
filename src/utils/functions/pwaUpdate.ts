const HOUR_SECONDS = 3600

export const parseUpdateCheckSeconds = (raw: unknown) => {
  const n = Number(raw)
  return Number.isInteger(n) && n > 0 ? n : HOUR_SECONDS
}

export type UpdateEnv = {
  doc: {
    visibilityState: string
    addEventListener(type: string, fn: () => void): void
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

export const createUpdateChecker = (checkSeconds: number, env: UpdateEnv) => ({
  onRegistered: (registration: { update: () => Promise<unknown> }) => {
    const check = () => {
      if (env.hasTypedInput()) return
      void registration.update().catch(() => undefined)
    }
    env.setInterval(check, checkSeconds * 1000)
    env.doc.addEventListener('visibilitychange', () => {
      if (env.doc.visibilityState === 'visible') check()
    })
  },
})
