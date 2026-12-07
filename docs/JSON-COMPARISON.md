# NQON and JSON

Both represent objects, arrays, strings, numbers, booleans and null. NQON uses equals rather than colons, allows bare unambiguous strings and identifier keys, implicit document braces, comments and optional commas. JSON requires quotes around keys and strings and does not permit comments or trailing commas. NQON's strict profile rejects duplicates, unpaired surrogates and overflow. JSON-to-NQON interoperability is semantic; original whitespace, escaping and comments are not retained.

```json
{"name":"Noqeri","active":true,"tags":["ai","native"]}
```
```nqon
name=Noqeri active=true tags=[ai native]
```

Use value APIs for non-object roots. Do not assume NQON is accepted by JSON parsers. See examples/json for equivalents and grammar/nqon.abnf for the byte grammar.
