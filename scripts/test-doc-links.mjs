#!/usr/bin/env node
// SPDX-License-Identifier: GPL-3.0-or-later
//
// Checks the documents a new user lands on first:
//   1. every relative link and image in them points at a file in the repo;
//   2. the README "Hook Reference" table lists exactly the hooks that the
//      amd64 build runs from config/hooks/live/;
//   3. the paths drawn in the README "Project Structure" tree exist.
//
// Run: node scripts/test-doc-links.mjs

import { existsSync, lstatSync, readdirSync, readFileSync } from 'fs'
import { dirname, join, resolve } from 'path'
import { fileURLToPath } from 'url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..')

const DOCS = [
  'README.md',
  'CONTRIBUTING.md',
  'SECURITY.md',
  'SUPPORT.md',
  'ROADMAP.md',
  'CHANGELOG.md',
  'arm64/README.md',
  'website/README.md',
  'docs/getting-started.md',
  'docs/examples.md',
]

let failures = 0
const fail = (msg) => {
  failures += 1
  console.log(`FAIL: ${msg}`)
}
const pass = (msg) => console.log(`PASS: ${msg}`)

// ── 1. Relative links ────────────────────────────────────────────────────────

function relativeTargets(markdown) {
  const targets = new Set()
  const patterns = [/\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g, /(?:src|href)="([^"]+)"/g]
  for (const pattern of patterns) {
    for (const match of markdown.matchAll(pattern)) {
      const target = match[1]
      if (/^(https?:|mailto:|#)/.test(target)) continue
      targets.add(target)
    }
  }
  return [...targets]
}

for (const doc of DOCS) {
  const docPath = join(ROOT, doc)
  if (!existsSync(docPath)) {
    fail(`${doc} is missing`)
    continue
  }
  const broken = relativeTargets(readFileSync(docPath, 'utf8')).filter((target) => {
    const file = target.split('#')[0]
    return file !== '' && !existsSync(resolve(dirname(docPath), file))
  })
  if (broken.length === 0) {
    pass(`${doc}: every relative link resolves`)
  } else {
    fail(`${doc}: broken relative links: ${broken.sort().join(', ')}`)
  }
}

// ── 2. README hook table vs. the hooks the amd64 build runs ─────────────────

const readme = readFileSync(join(ROOT, 'README.md'), 'utf8')

function section(heading) {
  const start = readme.indexOf(`\n${heading}\n`)
  if (start === -1) return null
  const rest = readme.slice(start + heading.length + 2)
  const end = rest.search(/\n#{2,3} /)
  return end === -1 ? rest : rest.slice(0, end)
}

const hookDir = join(ROOT, 'config/hooks/live')
// Symlinks are live-build's own stock hooks, not PAI's.
const treeHooks = readdirSync(hookDir)
  .filter((name) => /\.hook\.(chroot|binary)$/.test(name))
  .filter((name) => !lstatSync(join(hookDir, name)).isSymbolicLink())
  .map((name) => name.replace(/\.hook\.(chroot|binary)$/, ''))
  .sort()

const hookSection = section('### Hook Reference')
if (hookSection === null) {
  fail('README.md has no "### Hook Reference" section')
} else {
  const documented = [...hookSection.matchAll(/^\| `(\d{4}-[a-z0-9-]+)` \|/gm)].map((m) => m[1]).sort()
  const phantom = documented.filter((name) => !treeHooks.includes(name))
  const missing = treeHooks.filter((name) => !documented.includes(name))
  if (phantom.length === 0) {
    pass('README hook table names only hooks that exist in config/hooks/live/')
  } else {
    fail(`README hook table names hooks that are not in config/hooks/live/: ${phantom.join(', ')}`)
  }
  if (missing.length === 0) {
    pass('README hook table covers every hook in config/hooks/live/')
  } else {
    fail(`README hook table omits hooks from config/hooks/live/: ${missing.join(', ')}`)
  }
}

// ── 3. README project tree ───────────────────────────────────────────────────

const treeSection = section('## Project Structure')
if (treeSection === null) {
  fail('README.md has no "## Project Structure" section')
} else {
  // Rebuild each path from the box-drawing indentation: every nesting level
  // is four columns wide ("│   " or "    ") before the "├── " / "└── " marker.
  const stack = []
  const missingPaths = []
  for (const line of treeSection.split('\n')) {
    const match = line.match(/^((?:[│ ] {3})*)[├└]── (\S+)/)
    if (!match) continue
    const depth = match[1].length / 4
    stack.length = depth
    stack.push(match[2].replace(/\/$/, ''))
    const path = stack.join('/')
    if (!existsSync(join(ROOT, path))) missingPaths.push(path)
  }
  if (missingPaths.length === 0) {
    pass('README project tree shows only paths that exist')
  } else {
    fail(`README project tree shows paths that do not exist: ${missingPaths.join(', ')}`)
  }
}

console.log('')
if (failures > 0) {
  console.log(`${failures} check(s) failed`)
  process.exit(1)
}
console.log('all documentation checks passed')
