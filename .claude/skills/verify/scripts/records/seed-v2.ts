// Moves every item of a test user to version 2 through the API, the way the browser
// would: names sealed with the vault key (unwrapped from the saved recovery key) and
// bound to the real row id, then PUT with enc_version 2.
//   npx vite-node seed-v2.ts <a|b>
import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import {
  encryptField,
  parseRecoveryKey,
  unwrapWithRecoveryKey,
} from '../../../../../src/crypto'

const user = process.argv[2]
const repo = new URL('../../../../..', import.meta.url).pathname
const vaultScripts = `${repo}../vault/.claude/skills/verify/scripts`
const tokenSh = `${vaultScripts}/token.sh`
const api = 'http://localhost:9000/protected'
let token = ''
let tokenAt = 0
const headers = () => {
  if (Date.now() - tokenAt > 30000) {
    token = execFileSync(tokenSh, [user, 'good']).toString().trim()
    tokenAt = Date.now()
  }
  return {
    Authorization: `Bearer ${token}`,
    Origin: 'http://localhost:5173',
    'Content-Type': 'application/json',
  }
}
const call = async (method: string, path: string, body?: unknown) => {
  const res = await fetch(`${api}${path}`, {
    method,
    headers: headers(),
    body: body === undefined ? undefined : JSON.stringify(body),
  })
  if (!res.ok) throw new Error(`${method} ${path} ${res.status}`)
  return res.json()
}
const ids = execFileSync(tokenSh, ['ensure-users']).toString()
const userId = new RegExp(`${user}=(\\S+)`).exec(ids)![1]
const recovery = readFileSync(
  `${repo}.verify/state/recovery-${user}.txt`,
  'utf8'
)
const { vaultKey: key } = await unwrapWithRecoveryKey(
  await call('GET', '/keys'),
  parseRecoveryKey(recovery.trim())
)
const items: Array<{ id: number; name: string; category_id: number }> =
  await call('GET', '/items?order_by=name_asc')
for (const item of items) {
  await call('PUT', `/items/${item.id}`, {
    name: await encryptField(key, item.name, {
      userId,
      table: 'items',
      rowId: item.id,
      field: 'name',
      encVersion: 2,
    }),
    category_id: item.category_id,
    enc_version: 2,
  })
}
console.log(`moved ${items.length} items of user ${user} to version 2`)
