#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "=== Running NQON Cross-Language Binding Suite ==="

# 1. C11 + 2. C++17
cc -std=c11 -O2 bindings/c/nqon.c benchmarks/bench_nqon_vs_json.c -o /tmp/nqon_c_test && /tmp/nqon_c_test >/dev/null && echo "C11_BINDINGS_OK"
c++ -std=c++17 -O2 bindings/cpp/test_nqon.cpp -o /tmp/nqon_cpp_test && /tmp/nqon_cpp_test

# 3. Rust
(cd bindings/rust && cargo test --quiet) && echo "RUST_BINDINGS_OK"

# 4. Go
(cd bindings/go && go test ./...) >/dev/null && echo "GO_BINDINGS_OK"

# 5. Java
(cd bindings/java && javac Nqon.java NqonTest.java && java NqonTest && rm -f *.class)

# 6. Kotlin
kotlinc bindings/kotlin/Nqon.kt -include-runtime -d /tmp/nqon_kt.jar && java -jar /tmp/nqon_kt.jar

# 7. C#, 8. F#, 9. VB.NET
(cd bindings/csharp && dotnet run --nologo)
(cd bindings/fsharp && dotnet run --nologo)
(cd bindings/vbnet && dotnet run --nologo)

# 10. PHP, 11. Ruby, 12. Perl, 13. Python
php bindings/php/test_nqon.php
ruby bindings/ruby/test_nqon.rb
perl bindings/perl/test_nqon.pl
python3 -c "import sys; sys.path.insert(0, 'bindings/python'); import nqon; d = nqon.load(open('examples/project-latest.nqon')); assert d['version'] == '>' and d['packages']['forge'] == '>'; print('PYTHON_BINDINGS_OK')"

# 14. JavaScript (ESM + CJS), 15. TypeScript
node --import ./bindings/js/register.mjs -e "import cfg from './examples/project-latest.nqon'; if (cfg.version !== '>' || cfg.packages.forge !== '>') process.exit(1); console.log('JS_ESM_OK')"
node -e "import { createRequire } from 'node:module'; const req = createRequire(import.meta.url); req('./bindings/js/register.cjs'); const cfg = req('./examples/project-latest.nqon'); if (cfg.version !== '>') process.exit(1); console.log('JS_CJS_OK')"
(cd bindings/typescript && tsc && node dist/test_nqon.js && rm -rf dist)

# 16. AssemblyScript & 17. WebAssembly
asc bindings/assemblyscript/nqon.ts -O3 --outFile /tmp/as_nqon.wasm
node -e "import { readFileSync } from 'node:fs'; import { loadNqonWasm } from './bindings/wasm/nqon_wasm.mjs'; const w = await loadNqonWasm('/tmp/as_nqon.wasm'); if (!w.validate(readFileSync('examples/project-latest.nqon','utf8'))) process.exit(1); console.log('ASSEMBLYSCRIPT_WASM_OK')"
clang --target=wasm32 -O3 -nostdlib -Wl,--no-entry -Wl,--export=nqon_c_validate -Wl,--export=__heap_base -Wl,--import-memory bindings/c/nqon.c -o /tmp/c_nqon.wasm
node -e "import { readFileSync } from 'node:fs'; import { loadNqonWasm } from './bindings/wasm/nqon_wasm.mjs'; const w = await loadNqonWasm('/tmp/c_nqon.wasm'); if (!w.validate(readFileSync('examples/project-latest.nqon','utf8'))) process.exit(1); console.log('WASM_BINDINGS_OK')"

# 18. Dart, 19. Lua, 20. Bash, 21. Solidity
dart run bindings/dart/test/nqon_test.dart
lua5.4 bindings/lua/test_nqon.lua
bash bindings/bash/test_nqon.sh
solcjs --bin --abi bindings/solidity/NqonValidator.sol -o /tmp/sol_out >/dev/null && echo "SOLIDITY_BINDINGS_OK"

# 22. Groovy, 23. Clojure, 24. Haskell, 25. OCaml, 26. Erlang, 27. Elixir, 28. R
groovy bindings/groovy/Nqon.groovy
clojure bindings/clojure/nqon.clj
mkdir -p /tmp/hs_build && ghc -O2 -outputdir /tmp/hs_build bindings/haskell/Nqon.hs -o /tmp/nqon_hs && /tmp/nqon_hs
ocamlc bindings/ocaml/nqon.ml -o /tmp/nqon_ml && /tmp/nqon_ml
erlc -o /tmp bindings/erlang/nqon.erl && erl -pa /tmp -noshell -s nqon main
elixir bindings/elixir/nqon.exs
Rscript bindings/r/nqon.R

# 29. Fortran, 30. COBOL, 31. Objective-C
cc -std=c11 -O2 -c bindings/c/nqon.c -o /tmp/nqon_c.o
gfortran -O2 bindings/fortran/nqon.f90 /tmp/nqon_c.o -o /tmp/nqon_f90 && /tmp/nqon_f90
cobc -x -O2 bindings/cobol/nqon.cob /tmp/nqon_c.o -o /tmp/nqon_cob && /tmp/nqon_cob
gcc -O2 bindings/objc/nqon_test.m /tmp/nqon_c.o -o /tmp/nqon_objc && /tmp/nqon_objc

# 32. Scala, 33. Zig, 34. Swift, 35. Julia, 36. PowerShell
mkdir -p /tmp/scala_out && scalac -d /tmp/scala_out bindings/scala/Nqon.scala bindings/scala/TestNqon.scala && scala -cp /tmp/scala_out nqon.TestNqon
ZIG_BIN="${ZIG_BIN:-$(command -v zig || echo /tmp/toolchains/zig-linux-x86_64-0.13.0/zig)}"
"$ZIG_BIN" test bindings/zig/test_nqon.zig && "$ZIG_BIN" run bindings/zig/test_nqon.zig
SWIFTC_BIN="${SWIFTC_BIN:-$(command -v swiftc || echo /tmp/toolchains/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swiftc)}"
"$SWIFTC_BIN" bindings/swift/Nqon.swift bindings/swift/main.swift -o /tmp/nqon_swift && /tmp/nqon_swift
JULIA_BIN="${JULIA_BIN:-$(command -v julia || echo /tmp/toolchains/julia-1.11.3/bin/julia)}"
"$JULIA_BIN" bindings/julia/test_nqon.jl
PWSH_BIN="${PWSH_BIN:-$(command -v pwsh || echo /tmp/toolchains/pwsh/pwsh)}"
"$PWSH_BIN" -NoProfile -File bindings/powershell/test_nqon.ps1

echo "=== All 36 language bindings passed! ==="
