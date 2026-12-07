// SPDX-License-Identifier: Apache-2.0
open System.IO
open Noqeri.Nqon

let doc = parse (File.ReadAllText("../../examples/project-latest.nqon"))
match doc with
| Obj m ->
    if m.["name"] <> Str "demo" || m.["version"] <> Str ">" || m.["private"] <> Bool true then
        failwith "F# mismatch"
    printfn "FSHARP_BINDINGS_OK"
| _ -> failwith "expected object"
