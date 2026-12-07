// SPDX-License-Identifier: Apache-2.0
const fs = require('node:fs')
const path = require('node:path')
const { pathToFileURL } = require('node:url')

let cachedParse = null

require.extensions['.nqon'] = function registerNqon(mod, filename) {
  const text = fs.readFileSync(filename, 'utf8')
  if (!cachedParse) {
    // Load ESM parser synchronously via Node's createRequire-compatible fallback or inline minimal sync bridge
    // In Node 22+, require(esm) is supported!
    cachedParse = require(path.join(__dirname, 'index.mjs')).parse
  }
  mod.exports = cachedParse(text, { source: filename })
}
