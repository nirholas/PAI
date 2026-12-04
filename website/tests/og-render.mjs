// Renders one Open Graph image the way `astro build` does when it prerenders
// /og/*.png, and checks that a real 1200x630 PNG comes back.
//
// This is the step that takes the whole site build down when the image
// renderer cannot load under Node, so it is worth a check of its own that
// runs in a second instead of after a full build.
//
// Run: node tests/og-render.mjs   (Node 22.18+ loads the .ts module directly)

import assert from 'node:assert/strict'

const { renderOg } = await import('../src/pages/og/_og.ts')

const response = await renderOg(
  'PAI',
  'Private, offline AI on a bootable USB drive.',
)

assert.ok(response instanceof Response, 'renderOg resolves to a Response')
assert.equal(response.status, 200)
assert.equal(response.headers.get('content-type'), 'image/png')

const png = Buffer.from(await response.arrayBuffer())
assert.deepEqual(
  [...png.subarray(0, 8)],
  [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a],
  'body starts with the PNG signature',
)
// IHDR is the first chunk: width and height are the two big-endian uint32s
// that follow the 8-byte signature, 4-byte length and 4-byte chunk type.
assert.equal(png.subarray(12, 16).toString('latin1'), 'IHDR')
assert.equal(png.readUInt32BE(16), 1200, 'image is 1200 px wide')
assert.equal(png.readUInt32BE(20), 630, 'image is 630 px high')
assert.ok(png.length > 5000, `image has real content (${png.length} bytes)`)

// A second render must reuse the initialised renderer instead of failing on
// a double initialisation, because the build renders one image per app.
const again = await renderOg(
  'Flash',
  'Write PAI to a USB drive from your browser.',
)
const second = Buffer.from(await again.arrayBuffer())
assert.equal(second.readUInt32BE(16), 1200)
assert.notDeepEqual(second, png, 'different titles produce different images')

console.log(
  `PASS: rendered two 1200x630 OG images (${png.length} and ${second.length} bytes)`,
)
