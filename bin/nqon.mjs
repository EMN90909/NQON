#!/usr/bin/env node
// SPDX-License-Identifier: Apache-2.0
import { readFile, writeFile } from 'node:fs/promises'
import { parse, stringify, toJson, fromJson, format, validate } from '../bindings/js/index.mjs'

function usage() {
  console.error('usage: nqon <check|validate|to-json|from-json|format|get> <file> [arg]')
}

function getByPath(obj, pathStr) {
  let cur = obj
  const parts = pathStr.replace(/\[(\d+)\]/g, '.$1').split('.').filter(Boolean)
  for (const part of parts) {
    if (cur === null || cur === undefined || typeof cur !== 'object') return undefined
    cur = Array.isArray(cur) ? cur[Number(part)] : cur[part]
  }
  return cur
}

async function main() {
  const [cmd, file, arg] = process.argv.slice(2)
  if (!cmd || !file) {
    usage()
    process.exitCode = 2
    return
  }
  const text = await readFile(file, 'utf8')
  if (cmd === 'check' || cmd === 'validate') {
    validate(text, { source: file })
    console.log(`valid NQON: ${file}`)
    return
  }
  if (cmd === 'to-json') {
    const out = toJson(text, { source: file, space: 2 }) + '\n'
    if (arg) await writeFile(arg, out, 'utf8')
    else process.stdout.write(out)
    return
  }
  if (cmd === 'from-json') {
    const out = fromJson(text)
    if (arg) await writeFile(arg, out, 'utf8')
    else process.stdout.write(out)
    return
  }
  if (cmd === 'format') {
    const out = format(text, { source: file })
    await writeFile(arg || file, out, 'utf8')
    return
  }
  if (cmd === 'get') {
    if (!arg) { usage(); process.exitCode = 2; return }
    const val = getByPath(parse(text, { source: file }), arg)
    if (val === undefined) {
      console.error(`path not found: ${arg}`)
      process.exitCode = 1
      return
    }
    console.log(typeof val === 'string' ? val : JSON.stringify(val))
    return
  }
  usage()
  process.exitCode = 2
}

main().catch(err => {
  console.error(`nqon: ${err.message}`)
  process.exitCode = 1
})
