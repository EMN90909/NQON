# NQON 0.1 — Noqeri Object Notation

NQON is a language-independent UTF-8 data format for structured objects and configuration. Extension: .nqon. No executable semantics.

## Grammar (EBNF)

```ebnf
document = trivia, (object | entries), trivia, EOF ;
object = "{", trivia, entries, trivia, "}" ;
entries = [ entry, { separator, entry }, [ trivia, "," ] ] ;
entry = key, trivia, ("=", trivia, value | object) ;
key = identifier | string ;
identifier = (letter | "_"), {letter | digit | "_" | "-"} ;
value = object | array | string | atom ;
array = "[", trivia, [value, {separator, value}, [trivia, ","]], trivia, "]" ;
separator = trivia1 | (trivia, ",", trivia) ;
trivia = { whitespace | line-comment | block-comment } ;
trivia1 = (whitespace | line-comment | block-comment), trivia ;
line-comment = "//", { non-LF }, (LF | EOF) ;
block-comment = "/*", { character until first "*/" }, "*/" ;
number = ["-"], ("0" | nonzero, {digit}), [".", digit, {digit}],
         [("e" | "E"), ["+" | "-"], digit, {digit}] ;
```

An atom is a nonempty maximal run of UTF-8 scalar values excluding whitespace, ASCII controls, DEL, C1 controls, quote, backslash, comma, equals, brackets, braces and comment starts. Classify the whole atom in order: exact true/false, null, number matching the grammar, otherwise string. Numbers must round to finite IEEE-754 binary64 values; the reference parser preserves their original decimal lexemes (including negative zero and underflow). Non-number atoms such as 01 and 1.2.3 are strings. ASCII letter and digit classes apply to identifiers.

Strings use double quotes and JSON escapes (quote, backslash, slash, b, f, n, r, t, uXXXX). Reject raw U+0000–001F, malformed UTF-8, and unpaired escaped surrogates. Duplicate keys are errors after escape decoding, scoped to their containing object, including quoted vs bare keys. No Unicode normalization. Whitespace is ASCII space, tab, LF, VT, FF, CR, U+00A0, U+1680, U+2000–200A, U+2028, U+2029, U+202F, U+205F, U+3000, U+FEFF. Comments are not nested. Leading and doubled commas are invalid; one trailing comma is accepted. Empty documents represent empty objects. Top-level explicit objects are also accepted. Other top-level values require the separate value API.

## Compatibility

Based on the existing Noqeri Doc/NQON.md and Runtime/nqon.mjs. This version deliberately requires whitespace/comment or comma separators, disallows raw quote/backslash/control bytes in bare tokens, and requires valid Unicode scalar strings. These strictness rules close ambiguities tolerated by the legacy JavaScript parser. URLs with // or /* must be quoted. NQONL and NQSV are separate formats.

## Reference implementation limits

Maximum input 1 MiB; recursive depth parameter at most 32 (each nested value increments it); up to 1024 simultaneously active object keys across ancestor scopes. Duplicate checking is quadratic within a single object; all input is validated as UTF-8. JSON output retains member order and numeric spelling. No partial output may be consumed after an error. The input and destination slices must not overlap.

License: Apache-2.0.
