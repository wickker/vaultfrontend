const [port, mem] = [process.argv[2], Number(process.argv[3] || 19456)]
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
await evalJs(`(async()=>{const m=await import('/src/crypto/index.ts?t='+Date.now());window.__m=m;
 const p={...m.DEFAULT_KDF_PARAMS,memory_kib:${mem}};
 window.__b=(await m.createKeyBundle('perf-password',p)).bundle;return 1})()`)
const time = () =>
  evalJs(
    `(async()=>{const t=performance.now();await window.__m.unwrapWithPassword(window.__b,'perf-password');return performance.now()-t})()`
  )
const out = { unthrottled: [], throttled4x: [] }
for (let i = 0; i < 7; i++) {
  await send('Emulation.setCPUThrottlingRate', { rate: 1 })
  out.unthrottled.push(Math.round(await time()))
  await send('Emulation.setCPUThrottlingRate', { rate: 4 })
  out.throttled4x.push(Math.round(await time()))
}
await send('Emulation.setCPUThrottlingRate', { rate: 1 })
const med = (a) => [...a].sort((x, y) => x - y)[Math.floor(a.length / 2)]
console.log(
  JSON.stringify(
    {
      memory_kib: mem,
      ...out,
      median_unthrottled: med(out.unthrottled),
      median_4x: med(out.throttled4x),
      ua: await evalJs('navigator.userAgent'),
      cores: await evalJs('navigator.hardwareConcurrency'),
    },
    null,
    1
  )
)
ws.close()
