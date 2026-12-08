// Reads a test user's rows through the API and checks them against the seeded manifest, from
// outside the app: version 2 fields are opened with the vault key (unwrapped from the saved
// recovery key) and the real row id, version 1 fields are compared as stored. Exits 1 on any
// difference, a missing or extra row, or a duplicate. Prints counts, never values.
//   [UNWRAP_PASSWORD=<master password>] npx vite-node check-rows.ts <a|b> <manifest.json> [expected-v1-count]
// With UNWRAP_PASSWORD set the vault key comes from the password copy instead of the recovery copy.
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import {
  decryptField,
  parseRecoveryKey,
  unwrapWithPassword,
  unwrapWithRecoveryKey,
} from '../../../../../src/crypto'

type Manifest = {
  categories: Array<{ name: string; color: string }>
  items: Array<{
    name: string
    category: string
    records: Array<{ name: string; value: string }>
  }>
}

const [user, manifestPath, expectedV1 = '0'] = process.argv.slice(2)
const manifest: Manifest = JSON.parse(readFileSync(manifestPath, 'utf8'))
const repo = new URL('../../../../..', import.meta.url).pathname
const tokenSh = `${repo}../vault/.claude/skills/verify/scripts/token.sh`
const api = 'http://localhost:9000/protected'
const token = execFileSync(tokenSh, [user, 'good']).toString().trim()
const call = async (path: string) => {
  const res = await fetch(`${api}${path}`, {
    headers: {
      Authorization: `Bearer ${token}`,
      Origin: 'http://localhost:5173',
    },
  })
  if (!res.ok) throw new Error(`GET ${path} ${res.status}`)
  return res.json()
}
const userId = new RegExp(`${user}=(\\S+)`).exec(
  execFileSync(tokenSh, ['ensure-users']).toString()
)![1]
const bundle = await call('/keys')
const { vaultKey: key } = process.env.UNWRAP_PASSWORD
  ? await unwrapWithPassword(bundle, process.env.UNWRAP_PASSWORD)
  : await unwrapWithRecoveryKey(
      bundle,
      parseRecoveryKey(
        readFileSync(`${repo}.verify/state/recovery-${user}.txt`, 'utf8').trim()
      )
    )

type Wire = { id: number; enc_version: 1 | 2 }
const open = async (
  row: Wire,
  table: 'categories' | 'items' | 'records',
  field: 'name' | 'value',
  stored: string
) =>
  row.enc_version === 1
    ? stored
    : decryptField(key, stored, {
        userId,
        table,
        rowId: row.id,
        field,
        encVersion: 2,
      })

let bad = 0
let v1 = 0
const fail = (msg: string) => {
  bad += 1
  console.log(`FAIL ${msg}`)
}

const cats: Array<Wire & { name: string; color: string }> =
  await call('/categories')
const items: Array<Wire & { name: string; category_id: number }> = await call(
  '/items?order_by=name_asc'
)
const catName = new Map<number, string>()
const seenCats: Array<string> = []
for (const c of cats) {
  v1 += c.enc_version === 1 ? 1 : 0
  const name = await open(c, 'categories', 'name', c.name)
  catName.set(c.id, name)
  const want = manifest.categories.find((m) => m.name === name)
  if (!want) fail(`category ${c.id} is not in the manifest`)
  else if (want.color !== c.color) fail(`category ${c.id} changed color`)
  seenCats.push(name)
}
if (
  seenCats.length !== manifest.categories.length ||
  new Set(seenCats).size !== seenCats.length
)
  fail(
    `category count ${seenCats.length}, want ${manifest.categories.length}, or a duplicate`
  )

const seenItems: Array<string> = []
let nRecords = 0
const wantRecords = manifest.items.reduce((n, i) => n + i.records.length, 0)
for (const it of items) {
  v1 += it.enc_version === 1 ? 1 : 0
  const name = await open(it, 'items', 'name', it.name)
  seenItems.push(name)
  const want = manifest.items.find((m) => m.name === name)
  if (!want) {
    fail(`item ${it.id} is not in the manifest`)
    continue
  }
  if (catName.get(it.category_id) !== want.category)
    fail(`item ${it.id} moved category`)
  const group: { records: Array<Wire & { name: string; value: string }> } =
    await call(`/records?itemId=${it.id}`)
  const seen: Array<string> = []
  for (const r of group.records) {
    v1 += r.enc_version === 1 ? 1 : 0
    nRecords += 1
    const rn = await open(r, 'records', 'name', r.name)
    const rv = await open(r, 'records', 'value', r.value)
    seen.push(`${rn}\u0000${rv}`)
  }
  const expected = want.records.map((r) => `${r.name}\u0000${r.value}`).sort()
  if (JSON.stringify([...seen].sort()) !== JSON.stringify(expected))
    fail(`item ${it.id} records differ from the manifest`)
}
if (
  seenItems.length !== manifest.items.length ||
  new Set(seenItems).size !== seenItems.length
)
  fail(
    `item count ${seenItems.length}, want ${manifest.items.length}, or a duplicate`
  )
if (nRecords !== wantRecords)
  fail(`record count ${nRecords}, want ${wantRecords}`)
if (v1 !== Number(expectedV1)) fail(`${v1} version 1 rows, want ${expectedV1}`)
console.log(
  `${bad ? 'FAIL' : 'ok'} categories=${seenCats.length} items=${seenItems.length} records=${nRecords} v1=${v1} bad=${bad}`
)
process.exit(bad ? 1 : 0)
