#!/usr/bin/env node
// Pixel-diff two folders of PNG screenshots, file by file, with no dependencies.
//
//   node screens/pngdiff.mjs <base-dir> <new-dir> [diff-out-dir]
//
// Prints one line per file: the count of differing pixels, and the bounding box of the
// difference. A file in only one folder counts as a failure. With a third argument it
// writes <name>.diff.png for each file that differs (differing pixels in red over a
// faded copy of the new image). Exits 1 when any file differs.
import { crc32, inflateSync, deflateSync } from 'node:zlib'
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const [baseDir, newDir, outDir] = process.argv.slice(2)
if (!baseDir || !newDir) {
  console.error('usage: pngdiff.mjs <base-dir> <new-dir> [diff-out-dir]')
  process.exit(2)
}

const decode = (buf) => {
  let pos = 8
  let header
  const parts = []
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos)
    const type = buf.toString('latin1', pos + 4, pos + 8)
    const data = buf.subarray(pos + 8, pos + 8 + len)
    if (type === 'IHDR') {
      header = {
        width: data.readUInt32BE(0),
        height: data.readUInt32BE(4),
        depth: data[8],
        color: data[9],
        interlace: data[12],
      }
    }
    if (type === 'IDAT') parts.push(data)
    pos += 12 + len
  }
  if (!header || header.depth !== 8 || header.interlace !== 0)
    throw new Error('only 8-bit non-interlaced PNG is supported')
  const channels = { 2: 3, 6: 4 }[header.color]
  if (!channels) throw new Error(`unsupported PNG colour type ${header.color}`)
  const raw = inflateSync(Buffer.concat(parts))
  const stride = header.width * channels
  const out = Buffer.alloc(stride * header.height)
  for (let y = 0; y < header.height; y++) {
    const filter = raw[y * (stride + 1)]
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1))
    for (let x = 0; x < stride; x++) {
      const a = x >= channels ? out[y * stride + x - channels] : 0
      const b = y > 0 ? out[(y - 1) * stride + x] : 0
      const c =
        x >= channels && y > 0 ? out[(y - 1) * stride + x - channels] : 0
      let v = line[x]
      if (filter === 1) v += a
      else if (filter === 2) v += b
      else if (filter === 3) v += (a + b) >> 1
      else if (filter === 4) {
        const p = a + b - c
        const pa = Math.abs(p - a)
        const pb = Math.abs(p - b)
        const pc = Math.abs(p - c)
        v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c
      }
      out[y * stride + x] = v & 255
    }
  }
  return { width: header.width, height: header.height, channels, pixels: out }
}

const encode = ({ width, height, rgb }) => {
  const stride = width * 3
  const raw = Buffer.alloc((stride + 1) * height)
  for (let y = 0; y < height; y++)
    rgb.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride)
  const chunk = (type, data) => {
    const head = Buffer.alloc(8)
    head.writeUInt32BE(data.length, 0)
    head.write(type, 4, 'latin1')
    const tail = Buffer.alloc(4)
    tail.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), data])), 0)
    return Buffer.concat([head, data, tail])
  }
  const ihdr = Buffer.alloc(13)
  ihdr.writeUInt32BE(width, 0)
  ihdr.writeUInt32BE(height, 4)
  ihdr[8] = 8
  ihdr[9] = 2
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ])
}

const list = (dir) =>
  readdirSync(dir)
    .filter((f) => f.endsWith('.png'))
    .sort()
const base = new Set(list(baseDir))
const next = new Set(list(newDir))
let failed = false
if (outDir) mkdirSync(outDir, { recursive: true })

for (const name of [...new Set([...base, ...next])].sort()) {
  if (!base.has(name) || !next.has(name)) {
    console.log(`MISSING ${name}: only in ${base.has(name) ? 'base' : 'new'}`)
    failed = true
    continue
  }
  const a = decode(readFileSync(join(baseDir, name)))
  const b = decode(readFileSync(join(newDir, name)))
  if (a.width !== b.width || a.height !== b.height) {
    console.log(
      `SIZE ${name}: ${a.width}x${a.height} vs ${b.width}x${b.height}`
    )
    failed = true
    continue
  }
  let count = 0
  let [x0, y0, x1, y1] = [a.width, a.height, -1, -1]
  const rgb = Buffer.alloc(a.width * a.height * 3)
  for (let y = 0; y < a.height; y++) {
    for (let x = 0; x < a.width; x++) {
      const ia = (y * a.width + x) * a.channels
      const ib = (y * b.width + x) * b.channels
      const same =
        a.pixels[ia] === b.pixels[ib] &&
        a.pixels[ia + 1] === b.pixels[ib + 1] &&
        a.pixels[ia + 2] === b.pixels[ib + 2]
      const o = (y * a.width + x) * 3
      if (same) {
        for (let k = 0; k < 3; k++) rgb[o + k] = 128 + (b.pixels[ib + k] >> 1)
      } else {
        count++
        x0 = Math.min(x0, x)
        y0 = Math.min(y0, y)
        x1 = Math.max(x1, x)
        y1 = Math.max(y1, y)
        rgb[o] = 255
      }
    }
  }
  if (count === 0) {
    console.log(`same ${name}`)
    continue
  }
  failed = true
  console.log(`DIFF ${name}: ${count} px in box x ${x0}-${x1}, y ${y0}-${y1}`)
  if (outDir)
    writeFileSync(
      join(outDir, name.replace(/\.png$/, '.diff.png')),
      encode({ width: a.width, height: a.height, rgb })
    )
}
process.exit(failed ? 1 : 0)
