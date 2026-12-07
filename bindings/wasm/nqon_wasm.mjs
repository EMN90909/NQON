// SPDX-License-Identifier: Apache-2.0
// Host runner for WebAssembly NQON module (compiled from C11 or AssemblyScript)
import { readFileSync } from 'node:fs'

export async function loadNqonWasm(wasmPath) {
  const bytes = readFileSync(wasmPath)
  const memory = new WebAssembly.Memory({ initial: 4 })
  const { instance } = await WebAssembly.instantiate(bytes, { env: { memory } })
  const mem = instance.exports.memory || memory

  return {
    validate(text) {
      const enc = new TextEncoder().encode(text)
      const ptr = instance.exports.__heap_base ? Number(instance.exports.__heap_base) : 1024
      if (mem.buffer.byteLength < ptr + enc.length) mem.grow(1)
      new Uint8Array(mem.buffer, ptr, enc.length).set(enc)
      const fn = instance.exports.nqon_c_validate || instance.exports.nqon_validate_wasm
      return fn(ptr, enc.length) === 0
    }
  }
}
