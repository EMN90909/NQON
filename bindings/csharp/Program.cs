// SPDX-License-Identifier: Apache-2.0
using System.Diagnostics;
using Noqeri.Nqon;

var doc = NqonParser.Parse(File.ReadAllText("../../examples/project-latest.nqon"));
if ((string?)doc["name"] != "demo" || (string?)doc["version"] != ">" || (bool?)doc["private"] != true)
    throw new Exception("C# parse mismatch");
var pkgs = (Dictionary<string, object?>)doc["packages"]!;
if ((string?)pkgs["forge"] != ">") throw new Exception("C# forge mismatch");
bool dup = false;
try { NqonParser.Parse("a=1 a=2"); } catch (NqonException) { dup = true; }
if (!dup) throw new Exception("Expected duplicate key error");
Console.WriteLine("CSHARP_BINDINGS_OK");
