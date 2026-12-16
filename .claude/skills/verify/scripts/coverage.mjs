// Where each check of the eleven journeys at 1dea175 lives after PR 11.
//
//   node coverage.mjs list     print every old check as a coverage.md row, with the destination filled in
//                              where the new journeys hold the same title word for word
//   node coverage.mjs verify   check ../coverage.md against the scripts: every old check has one row, no
//                              row is invented, and each destination holds the text its row names exactly
//                              once, outside a comment
//
// The old checks are read from git (`git show 1dea175:...`), so the list does not move when the scripts do.
import { execFileSync } from 'node:child_process'
import { existsSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const BASE = '1dea175'
const here = dirname(fileURLToPath(import.meta.url))
const repo = resolve(here, '../../../..')
const JOURNEY_DIR = '.claude/skills/verify/scripts/journeys'
const OLD = [
  'a11y',
  'keys-setup',
  'keys-verifier',
  'keys-unlock',
  'keys-autolock',
  'cross-user',
  'records',
  'default-category',
  'keys-recover',
  'crypto',
  'pwa-update',
]
const NEW = ['auth.sh', 'smoke.sh', 'pwa-update.sh']

// The bash double-quoted string that starts at s[from] (just after the opening quote): its raw text. A `$(...)`
// inside it may hold quotes of its own, so it is skipped by its parentheses.
const quoted = (s, from) => {
  let i = from
  while (i < s.length && s[i] !== '"') {
    if (s[i] === '\\') i += 2
    else if (s[i] === '$' && s[i + 1] === '(') {
      let depth = 1
      i += 2
      while (depth > 0 && i < s.length) {
        if (s[i] === '(') depth++
        else if (s[i] === ')') depth--
        i++
      }
    } else i++
  }
  return s.slice(from, i)
}

// Every check a journey prints: `check "<title>"`, a hand-written `log "  ok: <title>"` or
// `log "  control: <title>"`, and crypto.sh's two `result: FAIL (<reason>)` gates.
export const oldChecks = () => {
  const out = []
  for (const journey of OLD) {
    const text = execFileSync(
      'git',
      ['show', `${BASE}:${JOURNEY_DIR}/${journey}.sh`],
      { cwd: repo, encoding: 'utf8' }
    )
    text.split('\n').forEach((line, i) => {
      if (/^check\(\)/.test(line) || /^\s*#/.test(line)) return
      const id = `${journey}:${i + 1}`
      for (const re of [/(?:^|[^a-z_])check "/g, /log "  (?:ok|control): /g]) {
        for (const m of line.matchAll(re)) {
          const title = quoted(line, m.index + m[0].length)
          out.push({
            id,
            title: m[0].includes('control') ? `control: ${title}` : title,
          })
        }
      }
      const gate = line.match(/result: FAIL \(([^)]*)\)/)
      if (gate) out.push({ id, title: `gate: ${gate[1]}` })
    })
  }
  return out
}

// A new journey's text without its comment lines, so a commented-out check no longer counts.
const readNew = (file) =>
  readFileSync(join(repo, JOURNEY_DIR, file), 'utf8')
    .split('\n')
    .filter((line) => !/^\s*#/.test(line))
    .join('\n')

const count = (text, s) => text.split(s).length - 1

// How often a title appears in a new journey: as a check title, or after `ok: ` / `control: `.
const titleCount = (text, title) =>
  count(text, `check "${title}"`) +
  count(text, `ok: ${title}"`) +
  count(text, `log "  ${title}"`)
const holds = (text, title) => titleCount(text, title) > 0

const cell = (s) => s.replaceAll('|', '\\|')

const list = () => {
  const news = Object.fromEntries(NEW.map((f) => [f, readNew(f)]))
  const lines = [
    '| id | check at 1dea175 | after | marker or reason |',
    '| --- | --- | --- | --- |',
  ]
  for (const { id, title } of oldChecks()) {
    const dest = NEW.find((f) => holds(news[f], title))
    lines.push(`| ${id} | ${cell(title)} | ${dest ?? '?'} | |`)
  }
  console.log(lines.join('\n'))
}

// A table row of coverage.md: | id | title | after | marker |. Prettier pads the cells and escapes `*` and `_`.
const rows = (md) =>
  md
    .split('\n')
    .filter((l) => /^\|\s*[a-z0-9-]+:\d+\s*\|/.test(l))
    .map((l) => {
      const c = l
        .replace(/^\|\s*/, '')
        .replace(/\s*\|\s*$/, '')
        .split(/(?<!\\)\|/)
        .map((x) =>
          x
            .trim()
            .replaceAll('\\|', '|')
            .replace(/\\([*_])/g, '$1')
        )
      return { id: c[0], title: c[1], after: c[2], marker: c[3] ?? '' }
    })

const verify = () => {
  const problems = []
  const old = oldChecks()
  const md = readFileSync(
    join(repo, '.claude/skills/verify/coverage.md'),
    'utf8'
  )
  const table = rows(md)
  const oldIds = new Map()
  for (const o of old) oldIds.set(`${o.id}|${o.title}`, o)
  const seen = new Set()
  for (const r of table) {
    const key = `${r.id}|${r.title}`
    if (!oldIds.has(key))
      problems.push(`row ${r.id} "${r.title}" is not a check at ${BASE}`)
    if (seen.has(key)) problems.push(`row ${r.id} "${r.title}" appears twice`)
    seen.add(key)
  }
  for (const o of old)
    if (!seen.has(`${o.id}|${o.title}`))
      problems.push(`no row for ${o.id} "${o.title}"`)

  const counts = {}
  for (const r of table) {
    const marker = r.marker || r.title
    counts[r.after.split(':')[0]] = (counts[r.after.split(':')[0]] ?? 0) + 1
    if (r.after === 'dropped') {
      if (!r.marker) problems.push(`${r.id} is dropped with no reason`)
    } else if (NEW.includes(r.after)) {
      const text = readNew(r.after)
      const n = r.marker ? count(text, marker) : titleCount(text, marker)
      if (n === 0)
        problems.push(`${r.id}: ${r.after} does not hold "${marker}"`)
      // A second copy would let one be deleted unnoticed, so each destination's text names one check.
      else if (n > 1)
        problems.push(
          `${r.id}: ${r.after} holds "${marker}" ${n} times; give each check its own title`
        )
    } else if (/^src\/.*\.test\.ts$/.test(r.after)) {
      const f = join(repo, r.after)
      if (!existsSync(f)) problems.push(`${r.id}: ${r.after} does not exist`)
      else if (!r.marker) problems.push(`${r.id}: name the test in ${r.after}`)
      else if (!readFileSync(f, 'utf8').includes(r.marker))
        problems.push(`${r.id}: ${r.after} has no test "${r.marker}"`)
    } else {
      problems.push(
        `${r.id}: "${r.after}" is not a journey, a unit test or dropped`
      )
    }
  }
  console.log(
    `${old.length} checks at ${BASE}, ${table.length} rows: ${Object.entries(
      counts
    )
      .map(([k, v]) => `${k} ${v}`)
      .join(', ')}`
  )
  if (problems.length) {
    console.log(problems.join('\n'))
    process.exit(1)
  }
  console.log('coverage: ok')
}

const cmd = process.argv[2]
if (cmd === 'list') list()
else if (cmd === 'verify') verify()
else {
  console.error('usage: node coverage.mjs list | verify')
  process.exit(2)
}
