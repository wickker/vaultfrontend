// Times dashboard open to first list render under CPU throttling, in the verify browser.
//   node dashboard.mjs <cdp-port> <expected-tiles> [runs=7] [rate=4]
// Each run goes Profile -> Dashboard by clicking the footer icons, so the vault stays
// unlocked. The clock starts at the Dashboard click and stops when the first item tile is
// in the DOM, which needs the items and categories requests to finish and, from PR 12 on,
// every row to be decrypted. Runs alternate with a throttle-off Profile visit.
const [port, expected, runs = '7', rate = '4'] = process.argv.slice(2)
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
const once = `(async () => {
  const until = (f, ms) => new Promise((ok, no) => {
    const t0 = performance.now()
    const tick = () => f() ? ok() : performance.now() - t0 > ms ? no(new Error('timeout')) : setTimeout(tick, 5)
    tick()
  })
  const foot = () => document.querySelectorAll('div[class*="h-[52px]"] > button')
  const tiles = () => document.querySelectorAll('div.grid[class*="h-[80px]"]')
  foot()[1].click()
  await until(() => location.pathname === '/profile', 30000)
  await new Promise((r) => setTimeout(r, 300))
  const t0 = performance.now()
  foot()[0].click()
  await until(() => tiles().length > 0, 30000)
  const ms = performance.now() - t0
  return { ms, tiles: tiles().length, errors: document.body.innerText.includes("couldn't decrypt") ? 1 : 0 }
})()`
const out = []
await send('Emulation.setCPUThrottlingRate', { rate: Number(rate) })
for (let i = 0; i < Number(runs); i++) {
  const r = await evalJs(once)
  await new Promise((r) => setTimeout(r, 500))
  out.push(r)
}
await send('Emulation.setCPUThrottlingRate', { rate: 1 })
const sorted = out.map((r) => r.ms).sort((a, b) => a - b)
const summary = {
  rate: Number(rate),
  runs: out.length,
  expected_tiles: Number(expected),
  tiles_seen: [...new Set(out.map((r) => r.tiles))],
  tiles_ok: out.every((r) => r.tiles === Number(expected)),
  undecryptable_seen: out.some((r) => r.errors),
  ms: out.map((r) => Math.round(r.ms)),
  median_ms: Math.round(sorted[Math.floor(sorted.length / 2)]),
  min_ms: Math.round(sorted[0]),
  max_ms: Math.round(sorted[sorted.length - 1]),
  cores: await evalJs('navigator.hardwareConcurrency'),
  ua: await evalJs('navigator.userAgent'),
}
console.log(JSON.stringify(summary, null, 1))
ws.close()
process.exit(summary.tiles_ok ? 0 : 3)
