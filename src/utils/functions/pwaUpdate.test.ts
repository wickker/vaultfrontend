import { describe, expect, it, vi } from 'vitest'
import {
  createUpdateScheduler,
  parseUpdateCheckSeconds,
  type UpdateEnv,
} from './pwaUpdate'

const setup = (visible = true, typed = false) => {
  const listeners: Record<string, Array<() => void>> = {}
  const doc: UpdateEnv['doc'] = {
    visibilityState: visible ? 'visible' : 'hidden',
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
  const apply = vi.fn()
  const update = vi.fn().mockResolvedValue(undefined)
  const scheduler = createUpdateScheduler(apply, 3600, env)
  scheduler.onRegistered({ update })
  const emit = (type: string) => listeners[type]?.forEach((fn) => fn())
  const show = () => {
    doc.visibilityState = 'visible'
    emit('visibilitychange')
  }
  const hide = () => {
    doc.visibilityState = 'hidden'
    emit('visibilitychange')
  }
  return { scheduler, apply, update, timers, emit, show, hide, state }
}

describe('createUpdateScheduler', () => {
  it('checks every hour and on each resume', () => {
    const t = setup()
    expect(t.timers).toHaveLength(1)
    expect(t.timers[0].ms).toBe(3600 * 1000)
    t.timers[0].fn()
    t.hide()
    expect(t.update).toHaveBeenCalledTimes(1)
    t.show()
    expect(t.update).toHaveBeenCalledTimes(2)
  })

  it('does not reload a visible tab the user has touched', () => {
    const t = setup()
    t.emit('keydown')
    t.scheduler.onNeedRefresh()
    expect(t.apply).not.toHaveBeenCalled()
  })

  it('applies the held update at the next resume', () => {
    const t = setup()
    t.emit('pointerdown')
    t.scheduler.onNeedRefresh()
    t.hide()
    expect(t.apply).not.toHaveBeenCalled()
    t.show()
    expect(t.apply).toHaveBeenCalledTimes(1)
  })

  it('applies an update that lands right after a resume', () => {
    const t = setup()
    t.emit('keydown')
    t.hide()
    t.show()
    t.scheduler.onNeedRefresh()
    expect(t.apply).toHaveBeenCalledTimes(1)
  })

  it('never applies while typed input is on the page', () => {
    const t = setup(true, true)
    t.hide()
    t.show()
    t.scheduler.onNeedRefresh()
    t.show()
    expect(t.apply).not.toHaveBeenCalled()
    t.state.typed = false
    t.show()
    expect(t.apply).toHaveBeenCalledTimes(1)
  })

  it('never applies to a hidden tab', () => {
    const t = setup(false)
    t.scheduler.onNeedRefresh()
    expect(t.apply).not.toHaveBeenCalled()
  })

  it('keeps going when an update check fails', () => {
    const t = setup()
    t.update.mockRejectedValueOnce(new Error('offline'))
    expect(() => t.timers[0].fn()).not.toThrow()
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
