import { describe, expect, it, vi } from 'vitest'
import {
  createUpdateChecker,
  parseUpdateCheckSeconds,
  type UpdateEnv,
} from './pwaUpdate'

const setup = (typed = false) => {
  const listeners: Record<string, Array<() => void>> = {}
  const doc: UpdateEnv['doc'] = {
    visibilityState: 'visible',
    addEventListener: (type, fn) => {
      ;(listeners[type] ??= []).push(fn)
    },
  }
  const timers: Array<{ fn: () => void; ms: number }> = []
  const state = { typed }
  const env: UpdateEnv = {
    doc,
    setInterval: (fn, ms) => timers.push({ fn, ms }),
    hasTypedInput: () => state.typed,
  }
  const update = vi.fn().mockResolvedValue(undefined)
  createUpdateChecker(3600, env).onRegistered({ update })
  const setVisibility = (v: string) => {
    doc.visibilityState = v
    listeners.visibilitychange?.forEach((fn) => fn())
  }
  const fireTimer = () => {
    const timer = timers[0]
    if (!timer) throw new Error('no timer was started')
    timer.fn()
  }
  return { update, timers, state, setVisibility, fireTimer }
}

describe('createUpdateChecker', () => {
  it('checks every hour and when the tab becomes visible', () => {
    const t = setup()
    expect(t.timers).toHaveLength(1)
    expect(t.timers[0]?.ms).toBe(3600 * 1000)
    t.fireTimer()
    expect(t.update).toHaveBeenCalledTimes(1)
    t.setVisibility('visible')
    expect(t.update).toHaveBeenCalledTimes(2)
  })

  it('does not check when the tab is hidden', () => {
    const t = setup()
    t.setVisibility('hidden')
    expect(t.update).not.toHaveBeenCalled()
  })

  it('never starts an update while an input holds text', () => {
    const t = setup(true)
    t.fireTimer()
    t.setVisibility('visible')
    expect(t.update).not.toHaveBeenCalled()
    t.state.typed = false
    t.setVisibility('visible')
    expect(t.update).toHaveBeenCalledTimes(1)
    t.state.typed = true
    t.fireTimer()
    expect(t.update).toHaveBeenCalledTimes(1)
  })

  it('keeps going when an update check fails', () => {
    const t = setup()
    t.update.mockRejectedValueOnce(new Error('offline'))
    expect(() => t.fireTimer()).not.toThrow()
  })
})

describe('parseUpdateCheckSeconds', () => {
  it('defaults to an hour and accepts positive integers', () => {
    expect(parseUpdateCheckSeconds(undefined)).toBe(3600)
    expect(parseUpdateCheckSeconds('0')).toBe(3600)
    expect(parseUpdateCheckSeconds('abc')).toBe(3600)
    expect(parseUpdateCheckSeconds('5')).toBe(5)
  })
})
