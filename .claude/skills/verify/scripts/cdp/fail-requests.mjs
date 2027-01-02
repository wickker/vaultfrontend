// Make one kind of request from the app tab fail the way a stopped API does, without touching
// the API. Usage: node fail-requests.mjs <cdp-port> <METHOD> <path> <log-file> [hold-ms]
// A `path` that ends in `*` matches every path that starts with the rest. With `hold-ms`, a
// matching request is not failed. It is sent after that long, as on a slow network.
//
// `agent-browser network route` cannot do this for a GET: while the dev service worker controls
// the page, the worker sends each GET itself and the route misses it. This script attaches to
// the page over CDP, tells the browser to bypass the service worker, and answers every request
// to `<path>` on the API with `net::ERR_CONNECTION_REFUSED` when its method matches. Everything
// else is continued untouched. It runs until it gets SIGTERM, which drops the interception.
//
// The log has one line per request it saw on that path: `<action> <METHOD> <url>`, where action
// is `fail`, `hold` or `pass`, and a first line `ready` once interception is on.
import { appendFileSync, writeFileSync } from 'node:fs'

const [port, method, path, logFile, holdMs] = process.argv.slice(2)
if (!port || !method || !path || !logFile) {
  console.error(
    'usage: fail-requests.mjs <cdp-port> <METHOD> <path> <log-file>'
  )
  process.exit(2)
}
const log = (line) => appendFileSync(logFile, `${line}\n`)
writeFileSync(logFile, '')

const targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json()
const page = targets.find(
  (t) => t.type === 'page' && t.url.startsWith('http://localhost:5173')
)
if (!page) {
  console.error('no app page')
  process.exit(1)
}
const ws = new WebSocket(page.webSocketDebuggerUrl)
let id = 0
const send = (m, params = {}) =>
  ws.send(JSON.stringify({ id: ++id, method: m, params }))

ws.addEventListener('message', (e) => {
  const m = JSON.parse(e.data)
  if (m.id !== undefined && m.result && m.id === 3) log('ready')
  if (m.method !== 'Fetch.requestPaused') return
  const { requestId, request } = m.params
  const url = new URL(request.url)
  const isPathMatch = path.endsWith('*')
    ? url.pathname.startsWith(path.slice(0, -1))
    : url.pathname === path
  if (isPathMatch && request.method === method) {
    if (holdMs) {
      log(`hold ${request.method} ${request.url}`)
      setTimeout(
        () => send('Fetch.continueRequest', { requestId }),
        Number(holdMs)
      )
    } else {
      log(`fail ${request.method} ${request.url}`)
      send('Fetch.failRequest', { requestId, errorReason: 'ConnectionRefused' })
    }
  } else {
    log(`pass ${request.method} ${request.url}`)
    send('Fetch.continueRequest', { requestId })
  }
})
ws.addEventListener('open', () => {
  send('Network.enable') // 1
  send('Network.setBypassServiceWorker', { bypass: true }) // 2
  send('Fetch.enable', {
    patterns: [
      {
        urlPattern: `*localhost:9000${path.replace(/\*$/, '')}*`,
        requestStage: 'Request',
      },
    ],
  }) // 3
})
const stop = () => process.exit(0)
process.on('SIGTERM', stop)
process.on('SIGINT', stop)
ws.addEventListener('close', stop)
