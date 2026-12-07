# NQON 0.3 — Noqeri Object Notation

NQON is a language-independent UTF-8 data format for structured objects and configuration. Extension: .nqon. No executable semantics.

## Grammar (EBNF)

The complete lexical grammar is in [grammar/nqon.ebnf](grammar/nqon.ebnf). A byte-oriented companion grammar is in [grammar/nqon.abnf](grammar/nqon.abnf). The following summarizes its structural productions.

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

## Data model and equivalence

An object is a finite mapping of unique Unicode strings to values. Object member order is not semantic; the implementation preserves input order for reproducible output. Arrays are ordered sequences. Strings are Unicode scalar sequences. Booleans and null are distinct from strings. Numeric decimal spellings are preserved by conversion, not evaluated by the parser. Consumers that use binary64 may round numbers; consumers requiring exact integers or decimal precision must retain their lexemes or use arbitrary-precision types. Negative zero is preserved in the spelling.

Object documents have implicit or explicit braces; the separate single-value grammar accepts any of the six JSON value kinds. An empty document is an empty object, not null. Quoting a key or value never changes the contents of the resulting string. A quoted numeric spelling is a string, not a number. No implicit date, binary, environment variable, reference or expression syntax exists.

## JSON interoperability

The native reverse converter accepts a strict JSON text with RFC 8259 whitespace, no comments and no trailing commas, subject to NQON's duplicate-key, Unicode scalar and finite-number requirements. JSON object documents use `nqon_from_json`; other root kinds use `nqon_value_from_json`. Conversion preserves member order and number spellings. Equivalent strings may be re-escaped, and whitespace/comments are not preserved. This is semantic interchange, not preservation of original source bytes. The reference compact writer emits one space between members/elements, equals signs, explicit nested objects, and quotes only when needed for the supported grammar. Empty objects render as {}. Formatting is idempotent within the reference implementation; it is not a cryptographic canonicalization standard.

## Media and transport

Extension: .nqon. UTF-8, no mandatory final newline. The format defines no registered IANA media type at this time. A private application may agree on a media type or use application/octet-stream; do not advertise a registered application/nqon type. Do not treat input as code. A single document is not a line-delimited stream; use NQONL for record-oriented datasets.

## Parser conformance

A conforming reader must consume the whole input, reject duplicate decoded keys, malformed escapes, invalid UTF-8, invalid nesting and overflowing number tokens, and maintain value types. It may impose documented resource limits. A writer must emit a valid representation that preserves data types and contents within the agreed numeric model. The reference native API returns errors instead of partial success; all output must be discarded after negative returns.

License: Apache-2.0.

## Access APIs

The reference implementation provides indexed trees for documents and single values, and optional file I/O. These are implementation facilities, not additions to the wire syntax. The format remains compatible with version 0.2.
