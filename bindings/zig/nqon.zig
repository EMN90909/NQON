// SPDX-License-Identifier: Apache-2.0
const std = @import("std");

pub const NqonError = error{ Syntax, DuplicateKey, MaxDepth, OutOfMemory };

pub fn validate(src: []const u8) NqonError!void {
    var i: usize = 0;
    i = skipTrivia(src, i);
    const exp = i < src.len and src[i] == '{';
    if (exp) i += 1;
    i = try parseEntries(src, i, exp, 0);
    i = skipTrivia(src, i);
    if (i != src.len) return NqonError.Syntax;
}

fn skipTrivia(s: []const u8, start: usize) usize {
    var i = start;
    while (i < s.len) {
        const c = s[i];
        if (c == ' ' or c == '\t' or c == '\n' or c == '\r') { i += 1; continue; }
        if (c == '/' and i + 1 < s.len and s[i + 1] == '/') {
            i += 2; while (i < s.len and s[i] != '\n') : (i += 1) {}
            continue;
        }
        break;
    }
    return i;
}

fn parseEntries(s: []const u8, start: usize, exp: bool, depth: usize) NqonError!usize {
    if (depth > 32) return NqonError.MaxDepth;
    var i = start;
    while (true) {
        i = skipTrivia(s, i);
        if (!exp and i >= s.len) return i;
        if (exp and i < s.len and s[i] == '}') return i + 1;
        if (i >= s.len) return NqonError.Syntax;
        if (s[i] == '"') {
            i += 1;
            while (i < s.len and s[i] != '"') : (i += 1) { if (s[i] == '\\') i += 1; }
            if (i >= s.len) return NqonError.Syntax;
            i += 1;
        } else {
            while (i < s.len and (std.ascii.isAlphanumeric(s[i]) or s[i] == '_' or s[i] == '-')) : (i += 1) {}
        }
        i = skipTrivia(s, i);
        if (i >= s.len) return NqonError.Syntax;
        if (s[i] == '=') {
            i = try parseVal(s, i + 1, depth + 1);
        } else if (s[i] == '{') {
            i = try parseEntries(s, i + 1, true, depth + 1);
        } else return NqonError.Syntax;
        i = skipTrivia(s, i);
        if (i < s.len and s[i] == ',') i += 1;
    }
}

fn parseVal(s: []const u8, start: usize, depth: usize) NqonError!usize {
    var i = skipTrivia(s, start);
    if (i >= s.len) return NqonError.Syntax;
    if (s[i] == '"') {
        i += 1;
        while (i < s.len and s[i] != '"') : (i += 1) { if (s[i] == '\\') i += 1; }
        if (i >= s.len) return NqonError.Syntax;
        return i + 1;
    }
    if (s[i] == '{') return parseEntries(s, i + 1, true, depth);
    if (s[i] == '[') {
        i += 1;
        while (true) {
            i = skipTrivia(s, i);
            if (i < s.len and s[i] == ']') return i + 1;
            i = try parseVal(s, i, depth + 1);
            i = skipTrivia(s, i);
            if (i < s.len and s[i] == ',') i += 1;
        }
    }
    const a = i;
    while (i < s.len and s[i] > 32 and s[i] != ',' and s[i] != '=' and s[i] != '{' and s[i] != '}' and s[i] != '[' and s[i] != ']' and s[i] != '"') : (i += 1) {}
    if (i == a) return NqonError.Syntax;
    return i;
}
