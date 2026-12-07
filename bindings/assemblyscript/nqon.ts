// SPDX-License-Identifier: Apache-2.0
// AssemblyScript NQON validator compiled to WebAssembly

@inline function isWs(c: i32): bool {
  return c == 32 || c == 9 || c == 10 || c == 13 || c == 11 || c == 12;
}

@inline function isIdentStart(c: i32): bool {
  return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95;
}

@inline function isIdentChar(c: i32): bool {
  return isIdentStart(c) || (c >= 48 && c <= 57) || c == 45;
}

@inline function isBareStop(c: i32, nxt: i32): bool {
  if (c <= 32 || c == 127) return true;
  if (c == 34 || c == 92 || c == 44 || c == 61 || c == 123 || c == 125 || c == 91 || c == 93) return true;
  return c == 47 && (nxt == 47 || nxt == 42);
}

function skipTrivia(ptr: usize, len: usize, i: usize): usize {
  while (i < len) {
    let c = load<u8>(ptr + i) as i32;
    if (isWs(c)) { i++; continue; }
    if (c == 47 && i + 1 < len) {
      let nxt = load<u8>(ptr + i + 1) as i32;
      if (nxt == 47) { i += 2; while (i < len && load<u8>(ptr + i) != 10) i++; continue; }
      if (nxt == 42) {
        i += 2;
        let closed = false;
        while (i + 1 < len) {
          if (load<u8>(ptr + i) == 42 && load<u8>(ptr + i + 1) == 47) { i += 2; closed = true; break; }
          i++;
        }
        if (!closed) return len + 1;
        continue;
      }
    }
    break;
  }
  return i;
}

function scanString(ptr: usize, len: usize, i: usize): usize {
  i++;
  while (i < len) {
    let c = load<u8>(ptr + i) as i32;
    i++;
    if (c == 34) return i;
    if (c < 32) return len + 1;
    if (c == 92) {
      if (i >= len) return len + 1;
      let e = load<u8>(ptr + i) as i32;
      i++;
      if (e == 117) {
        if (i + 4 > len) return len + 1;
        i += 4;
      }
    }
  }
  return len + 1;
}

function parseValue(ptr: usize, len: usize, i: usize, depth: i32): usize {
  if (depth > 32) return len + 1;
  i = skipTrivia(ptr, len, i);
  if (i >= len) return len + 1;
  let c = load<u8>(ptr + i) as i32;
  if (c == 34) return scanString(ptr, len, i);
  if (c == 123) return parseEntries(ptr, len, i + 1, true, depth + 1);
  if (c == 91) {
    i++;
    while (true) {
      i = skipTrivia(ptr, len, i);
      if (i > len) return len + 1;
      if (i < len && load<u8>(ptr + i) == 93) return i + 1;
      i = parseValue(ptr, len, i, depth + 1);
      if (i > len) return len + 1;
      i = skipTrivia(ptr, len, i);
      if (i < len && load<u8>(ptr + i) == 44) i++;
    }
  }
  let start = i;
  while (i < len) {
    let nxt = i + 1 < len ? (load<u8>(ptr + i + 1) as i32) : 0;
    if (isBareStop(load<u8>(ptr + i) as i32, nxt)) break;
    i++;
  }
  return i == start ? len + 1 : i;
}

function parseEntries(ptr: usize, len: usize, i: usize, exp: bool, depth: i32): usize {
  if (depth > 32) return len + 1;
  while (true) {
    i = skipTrivia(ptr, len, i);
    if (i > len) return len + 1;
    if (!exp && i == len) return i;
    if (exp && i < len && load<u8>(ptr + i) == 125) return i + 1;
    if (i >= len) return len + 1;
    if (load<u8>(ptr + i) == 34) {
      i = scanString(ptr, len, i);
    } else {
      if (!isIdentStart(load<u8>(ptr + i) as i32)) return len + 1;
      i++;
      while (i < len && isIdentChar(load<u8>(ptr + i) as i32)) i++;
    }
    if (i > len) return len + 1;
    i = skipTrivia(ptr, len, i);
    if (i >= len) return len + 1;
    let sep = load<u8>(ptr + i) as i32;
    if (sep == 61) i = parseValue(ptr, len, i + 1, depth + 1);
    else if (sep == 123) i = parseEntries(ptr, len, i + 1, true, depth + 1);
    else return len + 1;
    if (i > len) return len + 1;
    i = skipTrivia(ptr, len, i);
    if (i < len && load<u8>(ptr + i) == 44) i++;
  }
}

export function nqon_validate_wasm(ptr: usize, len: usize): i32 {
  let i = skipTrivia(ptr, len, 0);
  if (i > len) return -1;
  let end = (i < len && load<u8>(ptr + i) == 123)
    ? parseEntries(ptr, len, i + 1, true, 0)
    : parseEntries(ptr, len, i, false, 0);
  if (end > len) return -1;
  return skipTrivia(ptr, len, end) == len ? 0 : -1;
}
