# NQON — Noqeri Object Notation

A compact, language-independent UTF-8 data format for objects, configuration and structured information. The native reference implementation is entirely Noqeri.

```nqon
name=Noqeri
version="1.0"
active=true
server {
    host=localhost
    port=8080
}
platforms=[linux windows macos]
```

Six value types: object, array, string, number, boolean and null. Optional quotes and commas, comments, explicit or implicit object braces. Duplicate keys are rejected. No executable syntax.

## Specification and implementation

- [SPEC.md](SPEC.md) — normative format and interoperability rules.
- [grammar/nqon.ebnf](grammar/nqon.ebnf) — formal lexical and structural grammar.
- [src/nqon.noqeri](src/nqon.noqeri) — native recursive-descent parser, serializer, formatter and token tree.
- [docs/API.md](docs/API.md) — native function signatures and token layout.
- [docs/INTEROPERABILITY.md](docs/INTEROPERABILITY.md) — JSON and other languages.
- [docs/SECURITY.md](docs/SECURITY.md) — error model and bounded resource use.
- [examples/](examples/) — paired NQON/JSON samples.
- [tests/](tests/) — native conformance tests and reusable invalid input corpus.

## Native API

Import src/nqon.noqeri. Validate documents with nqon_validate, convert with nqon_to_json or nqon_from_json, compact with nqon_format, and build an indexed typed tree with nqon_parse_tree. Separate value APIs cover arrays and scalar roots. All take caller-owned byte slices; see API.md for return codes and resource limits. No external parser is required.

## Direct data access and files

- [Typed tree access](docs/TREE.md): object lookup, array indexing, decoded strings, boolean access, lengths, raw numbers and subtrees.
- [Native file API](docs/FILES.md): bounded file read, validation before writing, JSON loading.
- [ABNF grammar](grammar/nqon.abnf), [implementer's guide](docs/IMPLEMENTERS.md) and [JSON comparison](docs/JSON-COMPARISON.md).

## Language bindings & `.nqon` imports

- **Noqeri**: [src/nqon.noqeri](src/nqon.noqeri), [src/tree.noqeri](src/tree.noqeri), [src/file.noqeri](src/file.noqeri), [project.nqon](project.nqon)
- **JavaScript / TypeScript**: [bindings/js/](bindings/js/) (`@noqeri/nqon`) with ESM (`--import ./bindings/js/register.mjs`) and CJS (`require('./bindings/js/register.cjs')`) `.nqon` import support
- **Python**: [bindings/python/nqon.py](bindings/python/nqon.py) (`loads`, `load`, `dumps`, `dump`, `install_import_hook`)
- **C11**: [bindings/c/nqon.h](bindings/c/nqon.h) and [bindings/c/nqon.c](bindings/c/nqon.c) (zero-copy tape parser)
- **CLI**: [bin/nqon.mjs](bin/nqon.mjs) (`check`, `validate`, `to-json`, `from-json`, `format`, `get`)

## Build, test, and benchmark

Build the Noqeri compiler from https://github.com/EMN90909/Noqeri (CI pins a known revision).

```sh
for suite in parser serialization examples access corpus parity; do
  noqeri check "tests/$suite.noqeri"
  noqeri run "tests/$suite.noqeri" -O0
  noqeri emit-c "tests/$suite.noqeri" "$suite.c" -O3
  cc -std=c11 -O2 "$suite.c" -lm -o "$suite-test"
  "./$suite-test"
done
noqeri check tests/file.noqeri && noqeri run tests/file.noqeri -O0
```

Run the C11 NQON vs JSON memory-bandwidth benchmark:

```sh
cc -std=c11 -O3 -march=native bindings/c/nqon.c benchmarks/bench_nqon_vs_json.c -o bench_nqon
./bench_nqon
```

Each Noqeri test suite prints `0` on success. Generated C is a build artifact only. CI tests interpreted execution, native compilation at O0 and O3, JS/Python/C11 bindings, and the CLI.

Apache License 2.0; see [LICENSE](LICENSE). Native Unicode, lexical and JSON conversion routines adapted from [NQONL](https://github.com/EMN90909/NQONL), also Apache-2.0.
