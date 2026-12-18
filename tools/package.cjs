// Builds the Kronos Workshop release for Nuketown and checks it
// against the Workshop file rules (github.com/Divity/kronos-data/wiki):
//   mod.json, scripts/<name>.gsc, lua/<name>.lua, images/<name>.png
//   where <name> is lowercase letters, numbers and _. Anything else is
//   rejected.
//
// Output, in dist/:
//   release/        flat files to attach to the GitHub release
//   catalog.json    draft index.json entries (hash left empty: the
//                   reviewers fill it in)
// The version in mod.json supplies the GitHub tag used in the catalog URLs.
//
// Usage: node tools/package.cjs [--repo DellxCell/Nuketown] [--check]
// --check only validates the sources and writes nothing.
'use strict'
const fs = require('fs')
const path = require('path')

const root = path.resolve(__dirname, '..')
const args = process.argv.slice(2)
const check = args.includes('--check')
const repoArg = args.indexOf('--repo')
const repo = repoArg >= 0 ? args[repoArg + 1] : 'DellxCell/Nuketown'

const RULES = [
  /^mod\.json$/,
  /^scripts\/[a-z0-9_]+\.gsc$/,
  /^lua\/[a-z0-9_]+\.lua$/,
  /^images\/[a-z0-9_]+\.png$/,
]

const MODS = [
  {
    id: 'nuketown_survival',
    type: 'script',
    dir: path.join(root, 'nuketown_survival'),
    image: 'preview.jpg',
  },
]

function listFiles(dir, base = dir) {
  let out = []
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name)
    if (entry.isDirectory()) out = out.concat(listFiles(full, base))
    else out.push(path.relative(base, full).split(path.sep).join('/'))
  }
  return out.sort()
}

const problems = []
const catalog = []
const release = []

for (const mod of MODS) {
  // scripts/compiled/ is the cache Kronos writes when it loads a .gsc.
  // It is never part of the package.
  const files = listFiles(mod.dir).filter((f) => !f.startsWith('scripts/compiled/'))
  for (const f of files) {
    if (!RULES.some((r) => r.test(f))) problems.push(`${mod.id}: ${f} is not an allowed Workshop file`)
  }
  if (!files.includes('mod.json')) problems.push(`${mod.id}: missing mod.json`)

  let manifest = {}
  try {
    manifest = JSON.parse(fs.readFileSync(path.join(mod.dir, 'mod.json'), 'utf8'))
  } catch (e) {
    problems.push(`${mod.id}: mod.json does not parse (${e.message})`)
  }
  for (const key of ['name', 'author', 'version', 'description']) {
    if (!manifest[key]) problems.push(`${mod.id}: mod.json has no ${key}`)
  }

  // Every shipped image must be used by the mod's Lua, and every image the
  // Lua names must ship.
  const lua = files.filter((f) => f.startsWith('lua/'))
    .map((f) => fs.readFileSync(path.join(mod.dir, f), 'utf8')).join('\n')
  const images = files.filter((f) => f.startsWith('images/'))
  for (const f of images) {
    const name = path.basename(f, '.png')
    if (!lua.includes(`"${name}"`)) problems.push(`${mod.id}: ${f} is shipped but no Lua uses it`)
  }
  for (const m of lua.matchAll(/"(nd_[a-z0-9_]+)"/g)) {
    const used = m[1]
    if (/^nd_(stopwatch|icon|img)_/.test(used) && !images.includes(`images/${used}.png`)) {
      problems.push(`${mod.id}: Lua uses image ${used} but images/${used}.png is missing`)
    }
  }

  const version = manifest.version || '0'
  const entry = {
    id: mod.id,
    type: mod.type,
    name: manifest.name,
    author: manifest.author,
    version,
    description: manifest.description,
    image: '',
    files: [],
  }
  for (const f of files) {
    // Release assets are flat; a companion's mod.json gets a unique name.
    const asset = f === 'mod.json' && mod.id !== 'nuketown_survival' ? `${mod.id}_mod.json` : path.basename(f)
    const size = fs.statSync(path.join(mod.dir, f)).size
    entry.files.push({ name: f, size, hash: '', urls: [asset] })
    release.push({ from: path.join(mod.dir, f), asset })
  }
  catalog.push(entry)
}

// Release assets share one folder, so their names must not collide.
const seen = new Map()
for (const r of release) {
  if (seen.has(r.asset)) problems.push(`release asset name ${r.asset} is used twice`)
  seen.set(r.asset, r.from)
}

if (problems.length) {
  console.error('FAIL Workshop package:')
  for (const p of problems) console.error('  - ' + p)
  process.exit(1)
}

const version = catalog[0].version
const base = `https://github.com/${repo}/releases/download/v${version}/`
for (const entry of catalog) {
  entry.image = base + 'preview.jpg'
  for (const f of entry.files) f.urls = f.urls.map((a) => base + a)
}

if (!check) {
  const dist = path.join(root, 'dist')
  const out = path.join(dist, 'release')
  fs.rmSync(dist, { recursive: true, force: true })
  fs.mkdirSync(out, { recursive: true })
  for (const r of release) fs.copyFileSync(r.from, path.join(out, r.asset))
  fs.writeFileSync(path.join(dist, 'catalog.json'), JSON.stringify(catalog, null, 2) + '\n')
  console.log(`wrote dist/release (${release.length} files) and dist/catalog.json for v${version}`)
}
console.log('PASS Workshop package: only mod.json, scripts/*.gsc, lua/*.lua and used images/*.png')
