// Drive the app tab with a real finger, over CDP, as a phone would: agent-browser only has a
// mouse. Usage: node touch.mjs <cdp-port> <step>...
//   down x y      put a finger on the screen
//   move x y      slide it there
//   up            lift it
//   tap x y       down and up
//   wait ms
//   shot file.png
import { writeFileSync } from 'node:fs'

const [port, ...steps] = process.argv.slice(2)
const targets = await (await fetch(`http://127.0.0.1:${port}/json`)).json()
const page = targets.find(
  (t) => t.type === 'page' && t.url.startsWith('http://localhost:5173')
)
if (!page) {
  console.error('no app page')
  process.exit(1)
}
const ws = new WebSocket(page.webSocketDebuggerUrl)
await new Promise((res) => ws.addEventListener('open', res))
let id = 0
const waiting = new Map()
ws.addEventListener('message', (e) => {
  const m = JSON.parse(e.data)
  waiting.get(m.id)?.(m)
})
const send = (method, params = {}) =>
  new Promise((res, rej) => {
    waiting.set(++id, (m) =>
      m.error ? rej(new Error(m.error.message)) : res(m.result)
    )
    ws.send(JSON.stringify({ id, method, params }))
  })
const sleep = (ms) => new Promise((res) => setTimeout(res, ms))
const touch = (type, point) =>
  send('Input.dispatchTouchEvent', {
    type,
    touchPoints: point ? [point] : [],
  })

let finger
const down = async (x, y) => {
  finger = { x, y }
  await touch('touchStart', finger)
}
const move = async (x, y) => {
  const from = finger
  for (let i = 1; i <= 8; i++) {
    finger = {
      x: from.x + ((x - from.x) * i) / 8,
      y: from.y + ((y - from.y) * i) / 8,
    }
    await touch('touchMove', finger)
    await sleep(16)
  }
}
const up = () => touch('touchEnd')
const tap = async (x, y) => {
  await down(x, y)
  await sleep(20)
  await up()
}

await send('Emulation.setTouchEmulationEnabled', { enabled: true })
const next = () => steps.shift()
while (steps.length) {
  const step = next()
  if (step === 'down') await down(Number(next()), Number(next()))
  else if (step === 'move') await move(Number(next()), Number(next()))
  else if (step === 'up') await up()
  else if (step === 'tap') await tap(Number(next()), Number(next()))
  else if (step === 'wait') await sleep(Number(next()))
  else if (step === 'shot') {
    const file = next()
    const { data } = await send('Page.captureScreenshot')
    writeFileSync(file, Buffer.from(data, 'base64'))
  } else {
    console.error(`unknown step ${step}`)
    process.exit(2)
  }
}
await send('Emulation.setTouchEmulationEnabled', { enabled: false })
ws.close()
process.exit(0)
