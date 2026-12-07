# Interoperability

NQON and JSON use the same six value kinds, with explicit Unicode and number restrictions. The standalone specification is independent of the implementation language.

| JSON | NQON |
| --- | --- |
| {"name":"Noqeri"} | name=Noqeri |
| {"enabled":true} | enabled=true |
| {"value":"true"} | value="true" |
| {"items":[1,2,3]} | items=[1 2 3] |
| {"server":{"port":8080}} | server { port=8080 } |

## Shipped Language Bindings (`bindings/`)

This repository ships bindings across 36 languages/targets so `.nqon` works everywhere `.json` is used:

- **Core & Systems**: C ([bindings/c/](bindings/c/)), C++ ([bindings/cpp/](bindings/cpp/)), Rust ([bindings/rust/](bindings/rust/)), Go ([bindings/go/](bindings/go/)), Zig ([bindings/zig/](bindings/zig/)), Objective-C ([bindings/objc/](bindings/objc/)), Fortran ([bindings/fortran/](bindings/fortran/)), COBOL ([bindings/cobol/](bindings/cobol/)), WebAssembly ([bindings/wasm/](bindings/wasm/)), AssemblyScript ([bindings/assemblyscript/](bindings/assemblyscript/))
- **JVM & .NET**: Java ([bindings/java/](bindings/java/)), Kotlin ([bindings/kotlin/](bindings/kotlin/)), Scala ([bindings/scala/](bindings/scala/)), Groovy ([bindings/groovy/](bindings/groovy/)), Clojure ([bindings/clojure/](bindings/clojure/)), C# ([bindings/csharp/](bindings/csharp/)), F# ([bindings/fsharp/](bindings/fsharp/)), Visual Basic .NET ([bindings/vbnet/](bindings/vbnet/))
- **Web, Scripting & Mobile**: JavaScript ESM/CJS `.nqon` loaders ([bindings/js/](bindings/js/)), TypeScript ([bindings/typescript/](bindings/typescript/)), Python ([bindings/python/](bindings/python/)), PHP ([bindings/php/](bindings/php/)), Ruby ([bindings/ruby/](bindings/ruby/)), Dart ([bindings/dart/](bindings/dart/)), Swift ([bindings/swift/](bindings/swift/)), Lua ([bindings/lua/](bindings/lua/)), Perl ([bindings/perl/](bindings/perl/)), Bash ([bindings/bash/](bindings/bash/)), PowerShell ([bindings/powershell/](bindings/powershell/))
- **Functional, Scientific & Smart Contracts**: Haskell ([bindings/haskell/](bindings/haskell/)), OCaml ([bindings/ocaml/](bindings/ocaml/)), Erlang ([bindings/erlang/](bindings/erlang/)), Elixir ([bindings/elixir/](bindings/elixir/)), R ([bindings/r/](bindings/r/)), Julia ([bindings/julia/](bindings/julia/)), Solidity ([bindings/solidity/](bindings/solidity/))
- **Noqeri Native**: [src/nqon.noqeri](src/nqon.noqeri), [src/tree.noqeri](src/tree.noqeri), [src/file.noqeri](src/file.noqeri), [project.nqon](project.nqon)
- **CLI**: [bin/nqon.mjs](bin/nqon.mjs)

Run `bash bindings/test_all.sh` to execute the cross-language test suite.
