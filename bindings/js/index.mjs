// SPDX-License-Identifier: Apache-2.0
import { readFileSync, writeFileSync } from 'node:fs'
import { readFile, writeFile } from 'node:fs/promises'

const IDENT = /^[A-Za-z_][A-Za-z0-9_-]*$/
const NUMBER = /^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$/
const RESERVED = new Set(['true', 'false', 'null'])

function isUnicodeWs(code) {
  return (
    code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d ||
    code === 0x20 || code === 0xa0 || code === 0x1680 ||
    (code >= 0x2000 && code <= 0x200a) ||
    code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f ||
    code === 0x3000 || code === 0xfeff
  )
}

function isBareStopChar(ch, next) {
  if (ch === undefined) return true
  const code = ch.charCodeAt(0)
  if (code <= 0x20 || code === 0x7f || (code >= 0x80 && code <= 0x9f) || isUnicodeWs(code)) return true
  if (ch === '"' || ch === '\\' || ch === ',' || ch === '=' || ch === '{' || ch === '}' || ch === '[' || ch === ']') return true
  if (ch === '/' && (next === '/' || next === '*')) return true
  return false
}

class NqonParser {
  constructor(text, source = '<nqon>') {
    this.text = text
    this.source = source
    this.i = 0
    this.len = text.length
    this.depth = 0
  }

  fail(msg) {
    const err = new SyntaxError(`${this.source}:${this.i}: ${msg}`)
    err.code = 'NQON_PARSE_ERROR'
    throw err
  }

  skipTrivia() {
    const s = this.text
    const len = this.len
    while (this.i < len) {
      const ch = s[this.i]
      const code = ch.charCodeAt(0)
      if (isUnicodeWs(code)) {
        this.i++
        continue
      }
      if (ch === '/' && this.i + 1 < len) {
        const next = s[this.i + 1]
        if (next === '/') {
          this.i += 2
          while (this.i < len && s[this.i] !== '\n') this.i++
          continue
        }
        if (next === '*') {
          this.i += 2
          let closed = false
          while (this.i + 1 < len) {
            if (s[this.i] === '*' && s[this.i + 1] === '/') {
              this.i += 2
              closed = true
              break
            }
            this.i++
          }
          if (!closed) this.fail('unterminated block comment')
          continue
        }
      }
      break
    }
  }

  parseDocument() {
    this.skipTrivia()
    const val = this.i < this.len && this.text[this.i] === '{' ? this.parseObject(true) : this.parseEntries(false)
    this.skipTrivia()
    if (this.i < this.len) this.fail(`unexpected '${this.text[this.i]}'`)
    return val
  }

  parseSingleValue() {
    this.skipTrivia()
    const val = this.parseValue()
    this.skipTrivia()
    if (this.i < this.len) this.fail(`unexpected trailing '${this.text[this.i]}'`)
    return val
  }

  parseObject(explicit) {
    if (explicit) {
      if (this.text[this.i] !== '{') this.fail("expected '{'")
      this.i++
    }
    return this.parseEntries(explicit)
  }

  parseEntries(explicit) {
    if (++this.depth > 32) this.fail('maximum nesting depth exceeded')
    const out = Object.create(null)
    const s = this.text
    const len = this.len
    while (true) {
      this.skipTrivia()
      if (!explicit && this.i >= len) break
      if (explicit && this.i < len && s[this.i] === '}') {
        this.i++
        break
      }
      if (this.i >= len) this.fail("expected '}'")
      const key = this.parseKey()
      this.skipTrivia()
      if (this.i >= len) this.fail(`expected '=' or '{' after key '${key}'`)
      let val
      if (s[this.i] === '=') {
        this.i++
        val = this.parseValue()
      } else if (s[this.i] === '{') {
        val = this.parseObject(true)
      } else {
        this.fail(`expected '=' or '{' after key '${key}'`)
      }
      if (Object.prototype.hasOwnProperty.call(out, key)) {
        const err = new SyntaxError(`duplicate key '${key}'`)
        err.code = 'NQON_DUPLICATE_KEY'
        throw err
      }
      out[key] = val
      const before = this.i
      this.skipTrivia()
      if (this.i < len && s[this.i] === ',') {
        this.i++
        continue
      }
      if (!explicit && this.i >= len) break
      if (explicit && this.i < len && s[this.i] === '}') {
        this.i++
        break
      }
      if (this.i >= len || this.i === before) this.fail('expected separator between entries')
    }
    this.depth--
    return out
  }

  parseKey() {
    if (this.text[this.i] === '"') return this.parseString()
    const start = this.i
    const first = this.text[this.i]
    if (!first || !/[A-Za-z_]/.test(first)) this.fail('expected key')
    this.i++
    while (this.i < this.len && /[A-Za-z0-9_-]/.test(this.text[this.i])) this.i++
    return this.text.slice(start, this.i)
  }

  parseArray() {
    if (++this.depth > 32) this.fail('maximum nesting depth exceeded')
    this.i++ // '['
    const out = []
    const s = this.text
    const len = this.len
    while (true) {
      this.skipTrivia()
      if (this.i < len && s[this.i] === ']') {
        this.i++
        break
      }
      if (this.i >= len) this.fail("expected ']'")
      out.push(this.parseValue())
      const before = this.i
      this.skipTrivia()
      if (this.i < len && s[this.i] === ',') {
        this.i++
        continue
      }
      if (this.i < len && s[this.i] === ']') {
        this.i++
        break
      }
      if (this.i >= len || this.i === before) this.fail('expected separator in array')
    }
    this.depth--
    return out
  }

  parseValue() {
    this.skipTrivia()
    if (this.i >= this.len) this.fail('expected value')
    const ch = this.text[this.i]
    if (ch === '"') return this.parseString()
    if (ch === '{') return this.parseObject(true)
    if (ch === '[') return this.parseArray()
    return this.parseAtom()
  }

  parseString() {
    this.i++ // '"'
    const s = this.text
    const len = this.len
    let out = ''
    let chunkStart = this.i
    while (this.i < len) {
      const ch = s[this.i]
      const code = ch.charCodeAt(0)
      if (ch === '"') {
        out += s.slice(chunkStart, this.i)
        this.i++
        return out
      }
      if (code < 0x20) this.fail('unescaped control character in string')
      if (ch === '\\') {
        out += s.slice(chunkStart, this.i)
        this.i++
        if (this.i >= len) this.fail('unterminated escape')
        const esc = s[this.i++]
        switch (esc) {
          case '"': out += '"'; break
          case '\\': out += '\\'; break
          case '/': out += '/'; break
          case 'b': out += '\b'; break
          case 'f': out += '\f'; break
          case 'n': out += '\n'; break
          case 'r': out += '\r'; break
          case 't': out += '\t'; break
          case 'u': {
            if (this.i + 4 > len) this.fail('incomplete \\u escape')
            const hex = s.slice(this.i, this.i + 4)
            if (!/^[0-9A-Fa-f]{4}$/.test(hex)) this.fail('invalid \\u escape')
            const codeUnit = Number.parseInt(hex, 16)
            this.i += 4
            if (codeUnit >= 0xd800 && codeUnit <= 0xdbff) {
              if (this.i + 6 > len || s[this.i] !== '\\' || s[this.i + 1] !== 'u') this.fail('unpaired high surrogate')
              const lowHex = s.slice(this.i + 2, this.i + 6)
              if (!/^[0-9A-Fa-f]{4}$/.test(lowHex)) this.fail('invalid low surrogate')
              const low = Number.parseInt(lowHex, 16)
              if (low < 0xdc00 || low > 0xdfff) this.fail('invalid surrogate pair')
              this.i += 6
              out += String.fromCharCode(codeUnit, low)
            } else if (codeUnit >= 0xdc00 && codeUnit <= 0xdfff) {
              this.fail('unpaired low surrogate')
            } else {
              out += String.fromCharCode(codeUnit)
            }
            break
          }
          default: this.fail(`invalid escape \\${esc}`)
        }
        chunkStart = this.i
      } else {
        this.i++
      }
    }
    this.fail('unterminated string')
  }

  parseAtom() {
    const start = this.i
    const s = this.text
    const len = this.len
    while (this.i < len && !isBareStopChar(s[this.i], s[this.i + 1])) {
      this.i++
    }
    if (this.i === start) this.fail('expected value')
    const tok = s.slice(start, this.i)
    if (tok === 'true') return true
    if (tok === 'false') return false
    if (tok === 'null') return null
    if (NUMBER.test(tok)) {
      const num = Number(tok)
      if (!Number.isFinite(num)) this.fail(`non-finite number: ${tok}`)
      return num
    }
    return tok
  }
}

function isPlainObject(v) {
  if (v === null || typeof v !== 'object' || Array.isArray(v)) return false
  const proto = Object.getPrototypeOf(v)
  return proto === Object.prototype || proto === null
}

function isBareSafe(s) {
  if (s.length === 0 || RESERVED.has(s) || NUMBER.test(s)) return false
  if (s.includes('//') || s.includes('/*')) return false
  for (let i = 0; i < s.length; i++) {
    if (isBareStopChar(s[i], s[i + 1])) return false
  }
  return true
}

function encodeKey(k) {
  return IDENT.test(k) ? k : JSON.stringify(k)
}

function encodeScalar(v, compact, depth, indent) {
  if (typeof v === 'string') return isBareSafe(v) ? v : JSON.stringify(v)
  if (typeof v === 'number') {
    if (!Number.isFinite(v)) throw new TypeError('NQON cannot encode non-finite numbers')
    return Object.is(v, -0) ? '-0' : String(v)
  }
  if (typeof v === 'boolean') return v ? 'true' : 'false'
  if (v === null) return 'null'
  if (Array.isArray(v)) return encodeArray(v, compact, depth, indent)
  if (isPlainObject(v)) return encodeObject(v, compact, depth, indent, true)
  throw new TypeError(`NQON cannot encode ${typeof v}`)
}

function encodeArray(arr, compact, depth, indent) {
  if (arr.length === 0) return '[]'
  if (compact) return '[' + arr.map(x => encodeScalar(x, true, depth + 1, indent)).join(' ') + ']'
  const pad = indent.repeat(depth)
  const childPad = indent.repeat(depth + 1)
  return '[\n' + arr.map(x => childPad + encodeScalar(x, false, depth + 1, indent)).join('\n') + '\n' + pad + ']'
}

function encodeObject(obj, compact, depth, indent, braces) {
  const entries = Object.entries(obj)
  if (entries.length === 0) return '{}'
  if (compact) {
    const body = entries.map(([k, v]) => `${encodeKey(k)}=${encodeScalar(v, true, depth + 1, indent)}`).join(' ')
    return braces ? `{${body}}` : body
  }
  const pad = indent.repeat(depth)
  const childPad = indent.repeat(depth + (braces ? 1 : 0))
  const lines = entries.map(([k, v]) => {
    if (isPlainObject(v)) {
      const body = encodeObject(v, false, depth + (braces ? 1 : 0), indent, true)
      return `${childPad}${encodeKey(k)} ${body}`
    }
    return `${childPad}${encodeKey(k)} = ${encodeScalar(v, false, depth + (braces ? 1 : 0), indent)}`
  })
  return braces ? `{\n${lines.join('\n')}\n${pad}}` : lines.join('\n')
}

export function parse(text, options = {}) {
  if (typeof text !== 'string') throw new TypeError('NQON.parse expects a string')
  return new NqonParser(text, options.source).parseDocument()
}

export function parseValue(text, options = {}) {
  if (typeof text !== 'string') throw new TypeError('NQON.parseValue expects a string')
  return new NqonParser(text, options.source).parseSingleValue()
}

export function stringify(value, options = {}) {
  if (!isPlainObject(value)) throw new TypeError('NQON.stringify expects a plain object')
  const compact = options.compact ?? false
  const indent = typeof options.indent === 'number' ? ' '.repeat(options.indent) : (options.indent ?? '    ')
  const body = encodeObject(value, compact, 0, indent, false)
  return compact ? body : (body === '{}' ? '{}\n' : body + '\n')
}

export function stringifyValue(value, options = {}) {
  const compact = options.compact ?? true
  const indent = typeof options.indent === 'number' ? ' '.repeat(options.indent) : (options.indent ?? '    ')
  return encodeScalar(value, compact, 0, indent)
}

export function validate(text, options = {}) {
  parse(text, options)
  return true
}

export function toJson(text, options = {}) {
  const value = parse(text, options)
  return JSON.stringify(value, null, options.space)
}

export function fromJson(jsonText, options = {}) {
  const value = JSON.parse(jsonText)
  return stringify(value, options)
}

export function format(text, options = {}) {
  return stringify(parse(text, options), options)
}

export function loadFileSync(path) {
  return parse(readFileSync(path, 'utf8'), { source: String(path) })
}

export async function loadFile(path) {
  return parse(await readFile(path, 'utf8'), { source: String(path) })
}

export function saveFileSync(path, value, options = {}) {
  writeFileSync(path, stringify(value, options), 'utf8')
}

export async function saveFile(path, value, options = {}) {
  await writeFile(path, stringify(value, options), 'utf8')
}

export default {
  parse,
  parseValue,
  stringify,
  stringifyValue,
  validate,
  toJson,
  fromJson,
  format,
  loadFile,
  loadFileSync,
  saveFile,
  saveFileSync
}
