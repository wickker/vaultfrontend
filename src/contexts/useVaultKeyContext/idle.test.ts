import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { describeIdle, parseAutoLockSeconds, watchIdle } from './idle'

describe('parseAutoLockSeconds', () => {
  it('defaults to 900 for a missing, empty, zero, negative or non-numeric value', () => {
    for (const raw of [undefined, '', '0', '-5', 'soon', 'NaN']) {
      expect(parseAutoLockSeconds(raw)).toBe(900)
    }
  })

  it('reads a positive number', () => {
    expect(parseAutoLockSeconds('5')).toBe(5)
    expect(parseAutoLockSeconds('900')).toBe(900)
  })
})

describe('describeIdle', () => {
  it('uses minutes for whole minutes and seconds otherwise', () => {
    expect(describeIdle(900)).toBe('15 minutes')
    expect(describeIdle(60)).toBe('1 minute')
    expect(describeIdle(5)).toBe('5 seconds')
    expect(describeIdle(1)).toBe('1 second')
  })
})

describe('watchIdle', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => vi.useRealTimers())

  it('fires once after the idle limit', () => {
    const target = new EventTarget()
    const onIdle = vi.fn()
    watchIdle(target, 5, onIdle)
    vi.advanceTimersByTime(4999)
    expect(onIdle).not.toHaveBeenCalled()
    vi.advanceTimersByTime(1)
    expect(onIdle).toHaveBeenCalledTimes(1)
    vi.advanceTimersByTime(60_000)
    expect(onIdle).toHaveBeenCalledTimes(1)
  })

  it('counts from the last input', () => {
    const target = new EventTarget()
    const onIdle = vi.fn()
    watchIdle(target, 5, onIdle)
    vi.advanceTimersByTime(4000)
    target.dispatchEvent(new Event('keydown'))
    vi.advanceTimersByTime(4000)
    expect(onIdle).not.toHaveBeenCalled()
    vi.advanceTimersByTime(1000)
    expect(onIdle).toHaveBeenCalledTimes(1)
  })

  it('stops watching when cleaned up', () => {
    const target = new EventTarget()
    const onIdle = vi.fn()
    const stop = watchIdle(target, 5, onIdle)
    stop()
    vi.advanceTimersByTime(60_000)
    expect(onIdle).not.toHaveBeenCalled()
  })
})
