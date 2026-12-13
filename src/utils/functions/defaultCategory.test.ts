import { describe, expect, it, vi } from 'vitest'
import { ensureDefaultCategory } from './defaultCategory'

const deferred = () => {
  let resolve!: () => void
  const promise = new Promise<void>((r) => (resolve = r))
  return { promise, resolve }
}

describe('ensureDefaultCategory', () => {
  it('creates one when the user has no category', async () => {
    const create = vi.fn().mockResolvedValue({})
    expect(
      await ensureDefaultCategory('u', () => Promise.resolve(0), create)
    ).toBe(true)
    expect(create).toHaveBeenCalledTimes(1)
  })

  it('creates nothing when the user already has a category', async () => {
    const create = vi.fn()
    expect(
      await ensureDefaultCategory('u', () => Promise.resolve(1), create)
    ).toBe(false)
    expect(create).not.toHaveBeenCalled()
  })

  it('runs one creation at a time for concurrent callers', async () => {
    const gate = deferred()
    const create = vi.fn(() => gate.promise)
    const count = vi.fn().mockResolvedValue(0)
    const calls = [
      ensureDefaultCategory('u', count, create),
      ensureDefaultCategory('u', count, create),
      ensureDefaultCategory('u', count, create),
    ]
    await Promise.resolve()
    gate.resolve()
    expect(await Promise.all(calls)).toEqual([true, true, true])
    expect(count).toHaveBeenCalledTimes(1)
    expect(create).toHaveBeenCalledTimes(1)
  })

  it('does not share a creation between two users', async () => {
    const gate = deferred()
    const createA = vi.fn(() => gate.promise)
    const createB = vi.fn().mockResolvedValue({})
    const a = ensureDefaultCategory('a', () => Promise.resolve(0), createA)
    const b = ensureDefaultCategory('b', () => Promise.resolve(0), createB)
    await b
    expect(createB).toHaveBeenCalledTimes(1)
    gate.resolve()
    await a
    expect(createA).toHaveBeenCalledTimes(1)
  })

  it('counts again on the next call, so a second tab sees the first one', async () => {
    const create = vi.fn().mockResolvedValue({})
    const count = vi.fn().mockResolvedValueOnce(0).mockResolvedValueOnce(1)
    await ensureDefaultCategory('u', count, create)
    await ensureDefaultCategory('u', count, create)
    expect(create).toHaveBeenCalledTimes(1)
  })

  it('lets the next call retry after a failure', async () => {
    const create = vi
      .fn()
      .mockRejectedValueOnce(new Error('network'))
      .mockResolvedValueOnce({})
    await expect(
      ensureDefaultCategory('u', () => Promise.resolve(0), create)
    ).rejects.toThrow('network')
    expect(
      await ensureDefaultCategory('u', () => Promise.resolve(0), create)
    ).toBe(true)
  })
})
