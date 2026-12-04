import { describe, expect, it } from 'vitest'
import { migratePath, recoverPath, safeNext, unlockPath } from './next'

describe('safeNext', () => {
  it('keeps an in-app path with its query and hash', () => {
    expect(safeNext('/items/abc')).toBe('/items/abc')
    expect(safeNext('/categories?x=1#top')).toBe('/categories?x=1#top')
  })

  it('falls back to the dashboard for anything that could leave the app or loop', () => {
    for (const raw of [
      null,
      '',
      'items/1',
      '//evil.example',
      '/\\evil.example',
      '/\t/evil.example',
      '/\n/evil.example',
      '/\r/evil.example',
      '/\u0000/evil.example',
      'https://evil.example',
      '/unlock',
      '/unlock?next=/',
      '/setup',
      '/recover',
      '/recover?next=/profile',
      '/migrate',
      '/migrate?next=/',
    ]) {
      expect(safeNext(raw)).toBe('/')
    }
  })
})

describe('unlockPath', () => {
  it('leaves next off for the dashboard and encodes it otherwise', () => {
    expect(unlockPath('/')).toBe('/unlock')
    expect(unlockPath('/items/abc?x=1')).toBe(
      '/unlock?next=%2Fitems%2Fabc%3Fx%3D1'
    )
  })
})

describe('migratePath', () => {
  it('carries the path the user was heading to', () => {
    expect(migratePath('/')).toBe('/migrate')
    expect(migratePath('/profile')).toBe('/migrate?next=%2Fprofile')
  })
})

describe('recoverPath', () => {
  it('carries the path the user was heading to', () => {
    expect(recoverPath('/')).toBe('/recover')
    expect(recoverPath('/profile')).toBe('/recover?next=%2Fprofile')
  })
})
