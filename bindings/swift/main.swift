// SPDX-License-Identifier: Apache-2.0
import Foundation

let text = try String(contentsOfFile: "examples/project-latest.nqon", encoding: .utf8)
let doc = try parseNqon(text)
guard doc["name"] == .string("demo"),
      doc["version"] == .string(">"),
      doc["private"] == .bool(true),
      case let .object(pkgs)? = doc["packages"],
      pkgs["forge"] == .string(">") else {
    fatalError("Swift NQON mismatch")
}
print("SWIFT_BINDINGS_OK")
