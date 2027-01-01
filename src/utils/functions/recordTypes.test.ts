import { describe, expect, it } from 'vitest'
import { isValueHidden, recordTypeLabel } from './recordTypes'
import { BuiltInRecordType } from '@/utils/constants/enums'

describe('isValueHidden', () => {
  it('hides Password and Pin and no other built-in type', () => {
    const hidden = Object.values(BuiltInRecordType).filter((name) =>
      isValueHidden({ kind: 'builtin', name })
    )
    expect(hidden).toEqual(['Password', 'Pin'])
  })

  it('follows the switch of a type you named', () => {
    const hidden = [true, false].map((isHidden) =>
      isValueHidden({
        kind: 'custom',
        id: 1,
        unreadable: false,
        name: 'Gym',
        isHidden,
      })
    )
    expect(hidden).toEqual([true, false])
  })
})

describe('recordTypeLabel', () => {
  it('reads the name, or says the type will not decrypt', () => {
    expect(recordTypeLabel({ kind: 'builtin', name: 'Email' })).toBe('Email')
    expect(
      recordTypeLabel({
        kind: 'custom',
        id: 1,
        unreadable: true,
        isHidden: false,
      })
    ).toBe("Couldn't decrypt")
  })
})
