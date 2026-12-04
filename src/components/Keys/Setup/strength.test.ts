import { describe, expect, it } from 'vitest'
import { MIN_SCORE, isAccepted, loadScorer } from './strength'

describe('password strength', () => {
  it('refuses common and short passwords', async () => {
    const score = await loadScorer()
    for (const weak of ['password1', '12345678', 'qwertyuiop', 'Vault2026']) {
      expect(isAccepted(score(weak)), weak).toBe(false)
    }
  })

  it('accepts a long passphrase and a random string', async () => {
    const score = await loadScorer()
    expect(score('lantern-orbit-velvet-quartz-7')).toBeGreaterThanOrEqual(
      MIN_SCORE
    )
    expect(score('q8#Lm2vZ!x9Rt4Wp')).toBeGreaterThanOrEqual(MIN_SCORE)
  })

  it('scores the empty password 0', async () => {
    expect((await loadScorer())('')).toBe(0)
  })
})
