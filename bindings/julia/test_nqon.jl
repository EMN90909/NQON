# SPDX-License-Identifier: Apache-2.0
include("NQON.jl")
using .NQON

doc = NQON.parse(read("examples/project-latest.nqon", String))
@assert doc["name"] == "demo"
@assert doc["version"] == ">"
@assert doc["private"] == true
@assert doc["packages"]["forge"] == ">"
@assert doc["platforms"] == ["linux", "windows", "macos"]
println("JULIA_BINDINGS_OK")
