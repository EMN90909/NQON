# Typed tree access

Import src/tree.noqeri. Parse with nqon_parse_tree (object document) or nqon_parse_value_tree (any root). Slice the JSON buffer to json_size and the token table to 4 * returned token count before accessing. Keep both unchanged. The API uses caller-owned buffers and integer token indexes; it is not a mutable DOM. Only use tables returned successfully by the parser, never attacker-supplied token metadata.

| Function | Success |
| --- | --- |
| nqon_kind(tokens, id) | 1 object, 2 array, 3 string, 4 number, 5 bool, 6 null, 7 key |
| nqon_next(tokens, id) | next subtree index (may equal token count) |
| nqon_length(tokens, id) | direct member or element count |
| nqon_get(json, tokens, id, key) | member value token index, key is decoded UTF-8 |
| nqon_at(tokens, id, index) | array element token index, zero based |
| nqon_string(json, tokens, id, out) | decoded UTF-8 byte length |
| nqon_boolean(json, tokens, id) | 1 true, 0 false |
| nqon_raw(json, tokens, id, out) | compact JSON subtree byte length |

-1 means invalid index/type/metadata; -2 insufficient output space; -5 not found. A decoded empty string has length 0. Embedded NUL is legal; output is not NUL terminated. Do not overlap buffers. Numeric tokens are exposed as decimal lexemes, not rounded floating values. Object lookup compares Unicode scalar values, not source escape spelling. Access is linear in siblings. See tests/access.noqeri for runnable examples.
