# Interoperability

NQON and JSON use the same six value kinds, with explicit Unicode and number restrictions. The standalone specification is independent of the implementation language.

| JSON | NQON |
| --- | --- |
| {"name":"Noqeri"} | name=Noqeri |
| {"enabled":true} | enabled=true |
| {"value":"true"} | value="true" |
| {"items":[1,2,3]} | items=[1 2 3] |
| {"server":{"port":8080}} | server { port=8080 } |

## Shipped Language Bindings & `.nqon` Import Support

This repository ships bindings so `.nqon` works anywhere `.json` is used:

- **Noqeri**: [src/nqon.noqeri](src/nqon.noqeri), [src/tree.noqeri](src/tree.noqeri), [src/file.noqeri](src/file.noqeri), [project.nqon](project.nqon).
- **JavaScript / TypeScript / Node.js**: [bindings/js/](bindings/js/) (`@noqeri/nqon`) with `parse`, `stringify`, `toJson`, `fromJson`, `validate`, `format`, plus native `.nqon` ESM (`--import @noqeri/nqon/register`) and CommonJS (`require('@noqeri/nqon/register.cjs')`) import hooks.
- **Python**: [bindings/python/nqon.py](bindings/python/nqon.py) with `json`-compatible `loads`, `load`, `dumps`, `dump`, `to_json`, `from_json`, `validate`, `format`, and `install_import_hook()`.
- **C11**: [bindings/c/nqon.h](bindings/c/nqon.h) and [bindings/c/nqon.c](bindings/c/nqon.c) for zero-copy token-tape parsing (`nqon_c_parse`) and zero-allocation validation (`nqon_c_validate`).
- **CLI**: [bin/nqon.mjs](bin/nqon.mjs) (`check`, `validate`, `to-json`, `from-json`, `format`, `get <file> <path>`).

Keep strings quoted if they resemble reserved values or numbers, contain spaces, contain comment markers or are empty. Objects may be nested; arrays are ordered. A JSON root scalar or array uses the single-value API, not the object-document API.

NQON is not a subset of JSON and JSON is not generally valid NQON. Convert explicitly. NQONL is intended for record streams; NQSV is intended for tabular data.
