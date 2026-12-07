// SPDX-License-Identifier: Apache-2.0
export type NqonValue = string | number | boolean | null | NqonValue[] | { [key: string]: NqonValue };

export class NqonError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NqonError';
  }
}

const NUMBER_RX = /^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$/;

function isBareStop(ch: string, nxt: string): boolean {
  const code = ch.charCodeAt(0);
  if (code <= 0x20 || code === 0x7f) return true;
  if (ch === '"' || ch === '\\' || ch === ',' || ch === '=' || ch === '{' || ch === '}' || ch === '[' || ch === ']') return true;
  return ch === '/' && (nxt === '/' || nxt === '*');
}

class Parser {
  private i = 0;
  private depth = 0;
  constructor(private readonly s: string) {}

  parseDocument(): Record<string, NqonValue> {
    this.skipTrivia();
    const res = (this.i < this.s.length && this.s[this.i] === '{') ? this.parseObject(true) : this.parseEntries(false);
    this.skipTrivia();
    if (this.i !== this.s.length) throw new NqonError('trailing input');
    return res;
  }

  private skipTrivia(): void {
    while (this.i < this.s.length) {
      const c = this.s[this.i];
      if (c === ' ' || c === '\t' || c === '\n' || c === '\r' || c === '\v' || c === '\f') { this.i++; continue; }
      if (c === '/' && this.i + 1 < this.s.length) {
        if (this.s[this.i + 1] === '/') { this.i += 2; while (this.i < this.s.length && this.s[this.i] !== '\n') this.i++; continue; }
        if (this.s[this.i + 1] === '*') {
          this.i += 2; let closed = false;
          while (this.i + 1 < this.s.length) {
            if (this.s[this.i] === '*' && this.s[this.i + 1] === '/') { this.i += 2; closed = true; break; }
            this.i++;
          }
          if (!closed) throw new NqonError('unterminated block comment');
          continue;
        }
      }
      break;
    }
  }

  private parseString(): string {
    this.i++;
    let out = '';
    while (this.i < this.s.length) {
      const c = this.s[this.i++];
      if (c === '"') return out;
      if (c.charCodeAt(0) < 0x20) throw new NqonError('control char');
      if (c === '\\') {
        if (this.i >= this.s.length) throw new NqonError('unterminated escape');
        const e = this.s[this.i++];
        const map: Record<string, string> = { '"': '"', '\\': '\\', '/': '/', b: '\b', f: '\f', n: '\n', r: '\r', t: '\t' };
        if (e in map) out += map[e];
        else if (e === 'u') {
          out += String.fromCharCode(parseInt(this.s.slice(this.i, this.i + 4), 16));
          this.i += 4;
        } else throw new NqonError('invalid escape');
      } else out += c;
    }
    throw new NqonError('unterminated string');
  }

  private parseKey(): string {
    if (this.s[this.i] === '"') return this.parseString();
    const start = this.i;
    if (!/[A-Za-z_]/.test(this.s[this.i] ?? '')) throw new NqonError('expected key');
    this.i++;
    while (this.i < this.s.length && /[A-Za-z0-9_-]/.test(this.s[this.i])) this.i++;
    return this.s.slice(start, this.i);
  }

  private parseObject(exp: boolean): Record<string, NqonValue> { if (exp) this.i++; return this.parseEntries(exp); }

  private parseEntries(exp: boolean): Record<string, NqonValue> {
    if (++this.depth > 32) throw new NqonError('max depth');
    const out: Record<string, NqonValue> = {};
    while (true) {
      this.skipTrivia();
      if (!exp && this.i >= this.s.length) break;
      if (exp && this.i < this.s.length && this.s[this.i] === '}') { this.i++; break; }
      if (this.i >= this.s.length) throw new NqonError("expected '}'");
      const k = this.parseKey();
      this.skipTrivia();
      if (this.i >= this.s.length) throw new NqonError("expected '=' or '{'");
      let v: NqonValue;
      if (this.s[this.i] === '=') { this.i++; v = this.parseValue(); }
      else if (this.s[this.i] === '{') { v = this.parseObject(true); }
      else throw new NqonError("expected '=' or '{'");
      if (Object.prototype.hasOwnProperty.call(out, k)) throw new NqonError('duplicate key');
      out[k] = v;
      const before = this.i;
      this.skipTrivia();
      if (this.i < this.s.length && this.s[this.i] === ',') { this.i++; continue; }
      if (!exp && this.i >= this.s.length) break;
      if (exp && this.i < this.s.length && this.s[this.i] === '}') { this.i++; break; }
      if (this.i >= this.s.length || this.i === before) throw new NqonError('expected separator');
    }
    this.depth--;
    return out;
  }

  private parseArray(): NqonValue[] {
    if (++this.depth > 32) throw new NqonError('max depth');
    this.i++;
    const out: NqonValue[] = [];
    while (true) {
      this.skipTrivia();
      if (this.i < this.s.length && this.s[this.i] === ']') { this.i++; break; }
      if (this.i >= this.s.length) throw new NqonError("expected ']'");
      out.push(this.parseValue());
      const before = this.i;
      this.skipTrivia();
      if (this.i < this.s.length && this.s[this.i] === ',') { this.i++; continue; }
      if (this.i < this.s.length && this.s[this.i] === ']') { this.i++; break; }
      if (this.i >= this.s.length || this.i === before) throw new NqonError('expected separator');
    }
    this.depth--;
    return out;
  }

  private parseValue(): NqonValue {
    this.skipTrivia();
    if (this.i >= this.s.length) throw new NqonError('expected value');
    const c = this.s[this.i];
    if (c === '"') return this.parseString();
    if (c === '{') return this.parseObject(true);
    if (c === '[') return this.parseArray();
    const start = this.i;
    while (this.i < this.s.length) {
      const nxt = this.i + 1 < this.s.length ? this.s[this.i + 1] : '';
      if (isBareStop(this.s[this.i], nxt)) break;
      this.i++;
    }
    if (this.i === start) throw new NqonError('expected value');
    const tok = this.s.slice(start, this.i);
    if (tok === 'true') return true;
    if (tok === 'false') return false;
    if (tok === 'null') return null;
    if (NUMBER_RX.test(tok)) return Number(tok);
    return tok;
  }
}

export function parse(text: string): Record<string, NqonValue> {
  return new Parser(text).parseDocument();
}

export function validate(text: string): boolean {
  parse(text);
  return true;
}
