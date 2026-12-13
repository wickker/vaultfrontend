import { describe, expect, it } from 'vitest'
import { parseConfig } from '.'

const required = {
  VITE_BE_BASE_URL: 'http://localhost:9000',
  VITE_CLERK_PUBLISHABLE_KEY: 'pk_test_x',
}

describe('parseConfig', () => {
  it('accepts the required variables alone, and the optional seconds', () => {
    expect(parseConfig(required)).toEqual(required)
    expect(
      parseConfig({ ...required, VITE_AUTO_LOCK_SECONDS: '5' })
        .VITE_AUTO_LOCK_SECONDS
    ).toBe('5')
  })

  it('fails at startup naming each missing or bad variable', () => {
    expect(() => parseConfig({})).toThrow(
      'VITE_BE_BASE_URL, VITE_CLERK_PUBLISHABLE_KEY'
    )
    expect(() =>
      parseConfig({ ...required, VITE_BE_BASE_URL: 'not a url' })
    ).toThrow('VITE_BE_BASE_URL')
    expect(() =>
      parseConfig({ ...required, VITE_CLERK_PUBLISHABLE_KEY: '' })
    ).toThrow('VITE_CLERK_PUBLISHABLE_KEY')
  })
})
