import { describe, expect, it } from 'vitest'
import { checkTypeName, toTypeName } from './recordTypeName'
import { BuiltInRecordType } from '@/utils/constants/enums'

const existing = [
  ...Object.values(BuiltInRecordType),
  'Membership Number',
  'Café Code',
].map((name) => ({ name }))

const check = (input: string) => checkTypeName(input, existing)

describe('the saved name', () => {
  it.each([
    ['membership number', 'Membership Number'],
    ['  gym \t  code  ', 'Gym Code'],
    ['date of birth', 'Date of Birth'],
    ['the code to the gym', 'The Code to the Gym'],
    [
      'a an and at for in of on or the to',
      'A an and at for in of on or the to',
    ],
    ['iCloud ID', 'iCloud ID'],
    ['date Of birth', 'Date Of Birth'],
    ['(work) login', '(Work) Login'],
    ['2fa backup', '2fa Backup'],
    ['élan d’or', 'Élan D’or'],
    ['cafe\u0301 code', 'Café Code'],
    ['пароль банка', 'Пароль Банка'],
    ['会员 号码', '会员 号码'],
    ['🔑 spare', '🔑 Spare'],
  ])('%j saves as %j', (input, saved) => {
    expect(toTypeName(input)).toBe(saved)
  })
})

describe('the name checks', () => {
  it.each(['', '    '])('%j asks for a name', (input) => {
    expect(check(input)).toMatchObject({ message: 'Enter a name.' })
  })

  it('takes 30 characters and refuses 31', () => {
    expect(check('W'.repeat(30))).toMatchObject({ kind: 'valid' })
    expect(check('W'.repeat(31))).toMatchObject({
      message: 'Use 30 characters or fewer.',
    })
  })

  it('counts the cleaned name, and an emoji as one character', () => {
    expect(check(`  ${'a'.repeat(30)}  `)).toMatchObject({ kind: 'valid' })
    expect(check(`${'a'.repeat(29)}🔑`)).toMatchObject({ kind: 'valid' })
    expect(check('e\u0301'.repeat(30))).toMatchObject({ kind: 'valid' })
  })

  it('reports the length before the letters', () => {
    expect(check('*'.repeat(31))).toMatchObject({
      message: 'Use 30 characters or fewer.',
    })
  })

  it.each(['***', '🔑', '- -'])('%j needs a letter or number', (input) => {
    expect(check(input)).toMatchObject({
      message: 'Include a letter or number.',
    })
  })

  it.each(['7', 'é', 'ключ', '番号'])('%j is enough', (input) => {
    expect(check(input)).toMatchObject({ kind: 'valid' })
  })

  it.each([
    ['PIN', 'Pin'],
    [' pin ', 'Pin'],
    ['membership   NUMBER', 'Membership Number'],
    ['CAFE\u0301 CODE', 'Café Code'],
  ])('%j is taken by %j', (input, name) => {
    expect(check(input)).toEqual({
      kind: 'taken',
      message: `You already have “${name}”.`,
      taken: { name },
    })
  })

  it('tells an accented name from a plain one', () => {
    expect(check('cafe code')).toMatchObject({ kind: 'valid' })
  })

  it('tells a katakana name from a hiragana one', () => {
    expect(checkTypeName('カギ', [{ name: 'かぎ' }])).toMatchObject({
      kind: 'valid',
    })
  })

  it('lets the type being renamed keep its own name', () => {
    const types = [{ name: 'gym Number' }, { name: 'Passport Number' }]
    const isSelf = (t: { name: string }) => t === types[0]

    expect(checkTypeName('gym Number', types, isSelf)).toEqual({
      kind: 'valid',
      name: 'Gym Number',
    })
    expect(checkTypeName('passport number', types, isSelf)).toMatchObject({
      kind: 'taken',
    })
  })
})
