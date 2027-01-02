const MAX_LENGTH = 30

const SMALL_WORDS = new Set([
  'a',
  'an',
  'and',
  'at',
  'for',
  'in',
  'of',
  'on',
  'or',
  'the',
  'to',
])

// A word you capitalised yourself, such as iCloud, stays as typed.
const titleCase = (word: string, index: number) => {
  if (/[\p{Lu}\p{Lt}]/u.test(word)) return word
  if (index > 0 && SMALL_WORDS.has(word)) return word
  return word.replace(
    /^([^\p{L}\p{N}]*)(\p{L})/u,
    (_, lead: string, letter: string) => lead + letter.toUpperCase()
  )
}

export const toTypeName = (input: string) =>
  input
    .normalize('NFC')
    .trim()
    .replace(/\s+/g, ' ')
    .split(' ')
    .map(titleCase)
    .join(' ')

type TypeNameCheck<T> =
  | { kind: 'valid'; name: string }
  | { kind: 'invalid'; message: string }
  | { kind: 'taken'; message: string; taken: T }

export const checkTypeName = <T extends { name: string }>(
  input: string,
  existing: ReadonlyArray<T>,
  // The type being renamed, which may keep its own name.
  isSelf: (type: T) => boolean = () => false
): TypeNameCheck<T> => {
  const name = toTypeName(input)
  if (!name) return { kind: 'invalid', message: 'Enter a name.' }
  if ([...name].length > MAX_LENGTH)
    return {
      kind: 'invalid',
      message: `Use ${MAX_LENGTH} characters or fewer.`,
    }
  if (!/[\p{L}\p{N}]/u.test(name))
    return { kind: 'invalid', message: 'Include a letter or number.' }

  const taken = existing.find(
    (t) => !isSelf(t) && toTypeName(t.name).toLowerCase() === name.toLowerCase()
  )
  if (taken)
    return {
      kind: 'taken',
      message: `You already have “${taken.name}”.`,
      taken,
    }
  return { kind: 'valid', name }
}
