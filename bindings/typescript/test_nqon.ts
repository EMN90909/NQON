// SPDX-License-Identifier: Apache-2.0
import { parse, validate } from './nqon.js'

const doc = parse(`name = demo
version = >
private = true
packages {
    forge = ">"
}
platforms = [linux windows macos]`)
if (doc['name'] !== 'demo' || doc['version'] !== '>' || doc['private'] !== true) {
  throw new Error('TS parse mismatch')
}
const pkgs = doc['packages'] as Record<string, unknown>
if (pkgs['forge'] !== '>') throw new Error('TS forge mismatch')
validate('a=1 b=[true null]')
console.log('TYPESCRIPT_BINDINGS_OK')
