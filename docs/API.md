# Native Noqeri API

Import `src/nqon.noqeri`. Every public function returns an isize. Input is a UTF-8 []u8; destinations are caller-owned, non-overlapping slices.

| Function | Return on success |
| --- | --- |
| nqon_validate(data) | 0 |
| nqon_validate_value(data) | 0 |
| nqon_to_json(data, destination) | JSON byte count |
| nqon_value_to_json(data, destination) | JSON byte count |
| nqon_from_json(data, destination) | NQON byte count |
| nqon_value_from_json(data, destination) | NQON byte count |
| nqon_format(data, scratch, destination) | Compact NQON byte count |
| nqon_parse_tree(data, json, tokens, json_size) | Preorder token count |

All negative returns are terminal errors: -1 malformed input, invalid Unicode or overflow; -2 insufficient capacity; -3 implementation resource limit; -4 duplicate key. Output is not NUL terminated and is invalid on error. Retry with a larger buffer if capacity is insufficient. The formatter uses a caller-owned JSON scratch buffer; the intermediate JSON also must fit the reverse converter's 1 MiB input limit.

## Typed token tree

The parser writes JSON and a flat token table. Each token occupies four usize slots: kind, start byte, exclusive end byte, next sibling/subtree-end index. The start/end refer to the generated JSON buffer, not the original source. The json_size pointer receives the number of valid JSON bytes on success. Strings and keys include their JSON quotes/escapes; consumers decode them as JSON strings. Number tokens are original decimal spellings. Object key tokens precede their associated value tokens. Use the value's subtree-end index to skip a complete member. Array elements begin directly after the array token and are skipped using subtree-end indexes. A leaf's subtree-end is its index plus one. The root is token zero.

Kinds: 1 object, 2 array, 3 string, 4 number, 5 boolean, 6 null, 7 object key. There is no heap allocation or external JSON parser. This is an indexed tree rather than a mutable DOM.

For `a=[1 true]`, preorder tokens are object, key, array, number, boolean. The array's subtree-end is 5, the same as the root's. The root spans the entire emitted JSON document.

See `tests/serialization.noqeri` for native API calls and checks.

## Extended API

`nqon_parse_value_tree(data, json, tokens, json_size)` uses the same layout for any root value. Import `src/tree.noqeri` for typed access and `src/file.noqeri` for optional file I/O. See [TREE.md](TREE.md) and [FILES.md](FILES.md) for signatures and additional error codes.
