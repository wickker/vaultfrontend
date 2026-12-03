export const MIN_SCORE = 3
const MAX_SCORED_CHARS = 128

export type Score = 0 | 1 | 2 | 3 | 4

type Scorer = (password: string) => Score

let scorer: Promise<Scorer> | undefined

export const loadScorer = (): Promise<Scorer> => {
  scorer ??= Promise.all([
    import('@zxcvbn-ts/core'),
    import('@zxcvbn-ts/language-common'),
    import('@zxcvbn-ts/language-en'),
  ]).then(([core, common, en]) => {
    const factory = new core.ZxcvbnFactory({
      dictionary: { ...common.dictionary, ...en.dictionary },
      graphs: common.adjacencyGraphs,
      translations: en.translations,
    })
    return (password) =>
      factory.check(password.slice(0, MAX_SCORED_CHARS)).score
  })
  return scorer
}

export const isAccepted = (score: Score): boolean => score >= MIN_SCORE
