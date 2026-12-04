// Times opening 200 version 2 items on their own (no network, no render) in the verify
// browser at 1x and 4x CPU throttling, using the app's own openItem.
//   node decrypt.mjs <cdp-port> [count=200] [runs=9]
const [port, count = '200', runs = '9'] = process.argv.slice(2)
const targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json()
const page = targets.find(
  (t) => t.type === 'page' && t.url.startsWith('http://localhost:5173')
)
const ws = new WebSocket(page.webSocketDebuggerUrl)
await new Promise((r) => (ws.onopen = r))
let id = 0
const pending = new Map()
ws.onmessage = (m) => {
  const d = JSON.parse(m.data)
  pending.get(d.id)?.(d)
}
const send = (method, params = {}) =>
  new Promise((res) => {
    const i = ++id
    pending.set(i, res)
    ws.send(JSON.stringify({ id: i, method, params }))
  })
const evalJs = async (expression) => {
  const r = await send('Runtime.evaluate', {
    expression,
    awaitPromise: true,
    returnByValue: true,
  })
  if (r.result.exceptionDetails)
    throw new Error(JSON.stringify(r.result.exceptionDetails))
  return r.result.result.value
}
await evalJs(`(async()=>{
  const c = await import('/src/crypto/index.ts?t='+Date.now())
  const r = await import('/src/utils/functions/rows.ts?t='+Date.now())
  const { vaultKey } = await c.createKeyBundle('perf-password', { ...c.DEFAULT_KDF_PARAMS, memory_kib: 7168 })
  const scope = { key: vaultKey, userId: 'user_perf' }
  window.__rows = await Promise.all(Array.from({ length: ${count} }, async (_, i) => ({
    id: i + 1, category_id: 1, created_at: 'x', enc_version: 2,
    name: await r.sealField(scope, 'items', i + 1, 'name', 'perf-item-' + i),
  })))
  window.__open = async () => {
    const t = performance.now()
    const out = await Promise.all(window.__rows.map((w) => r.openItem(scope, w)))
    return { ms: performance.now() - t, bad: out.filter((x) => x.unreadable).length }
  }
  return 1
})()`)
const med = (a) => [...a].sort((x, y) => x - y)[Math.floor(a.length / 2)]
const out = {}
for (const rate of [1, 4]) {
  await send('Emulation.setCPUThrottlingRate', { rate })
  const ms = []
  let bad = 0
  for (let i = 0; i < Number(runs); i++) {
    const r = await evalJs('window.__open()')
    ms.push(Math.round(r.ms * 10) / 10)
    bad += r.bad
  }
  out[`rate_${rate}`] = { ms, median_ms: med(ms), unreadable: bad }
}
await send('Emulation.setCPUThrottlingRate', { rate: 1 })
console.log(JSON.stringify({ count: Number(count), ...out }, null, 1))
ws.close()
