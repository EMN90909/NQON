# NQON

Noqeri Object Notation — compact, portable structured data and project manifests.

```nqon
name = Noqeri
version = "1.0"
private = true
packages {
    forge = "1.2"
    postgres = "2.0"
}
platforms = [linux windows macos]
```

The standalone parser is implemented entirely in Noqeri; no JavaScript runtime or foreign parser is needed. The format is language-independent. See [SPEC.md](SPEC.md) for grammar and compatibility details.

## API

Import `src/nqon.noqeri`. All APIs take UTF-8 byte slices. `nqon_validate(data)` validates a document and returns 0 on success; `nqon_to_json(data, destination)` returns the number of JSON bytes written. `nqon_validate_value` and `nqon_value_to_json` support individual values. Output is a lossless JSON representation of the parsed structure (not a Noqeri in-memory object tree). Caller supplies a non-overlapping output buffer. Errors: -1 syntax/Unicode/number overflow, -2 output capacity, -3 resource limit, -4 duplicate key. Output may be partial on failure.

## Build and test

Using the Noqeri compiler from https://github.com/EMN90909/Noqeri:

```sh
noqeri check tests/parser.noqeri
noqeri run tests/parser.noqeri -O0
noqeri emit-c tests/parser.noqeri parser.c -O3
cc -std=c11 -O2 parser.c -lm -o parser-test
./parser-test
```

Tests print 0 on success; the compiler-generated C is a build artifact, not a parser source dependency. The included CI pins the compiler revision used by NQONL's native workflow. No compiler integration or release binaries are implied.

Apache License 2.0; see [LICENSE](LICENSE). Native Unicode/lexical parsing routines adapted from [NQONL](https://github.com/EMN90909/NQONL), also Apache-2.0.
