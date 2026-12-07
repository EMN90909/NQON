// SPDX-License-Identifier: Apache-2.0
import Foundation

public enum NqonValue: Equatable {
    case nullValue
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([NqonValue])
    case object([String: NqonValue])
}

public enum NqonError: Error {
    case syntax(String)
    case duplicateKey(String)
}

public func parseNqon(_ text: String) throws -> [String: NqonValue] {
    let chars = Array(text)
    var i = 0
    func skipTrivia() {
        while i < chars.count {
            let c = chars[i]
            if c == " " || c == "\t" || c == "\n" || c == "\r" { i += 1; continue }
            if c == "/" && i + 1 < chars.count && chars[i + 1] == "/" {
                i += 2; while i < chars.count && chars[i] != "\n" { i += 1 }; continue
            }
            break
        }
    }
    func parseStr() throws -> String {
        i += 1
        var out = ""
        while i < chars.count {
            let c = chars[i]; i += 1
            if c == "\"" { return out }
            if c == "\\" {
                guard i < chars.count else { throw NqonError.syntax("unterminated escape") }
                out.append(chars[i]); i += 1
            } else { out.append(c) }
        }
        throw NqonError.syntax("unterminated string")
    }
    func parseKey() throws -> String {
        if chars[i] == "\"" { return try parseStr() }
        let start = i
        while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == "-") { i += 1 }
        return String(chars[start..<i])
    }
    func parseEntries(_ exp: Bool) throws -> [String: NqonValue] {
        var out: [String: NqonValue] = [:]
        while true {
            skipTrivia()
            if !exp && i >= chars.count { break }
            if exp && i < chars.count && chars[i] == "}" { i += 1; break }
            let k = try parseKey()
            skipTrivia()
            let v: NqonValue
            if chars[i] == "=" { i += 1; v = try parseVal() }
            else if chars[i] == "{" { i += 1; v = .object(try parseEntries(true)) }
            else { throw NqonError.syntax("expected '=' or '{'") }
            if out[k] != nil { throw NqonError.duplicateKey(k) }
            out[k] = v
            skipTrivia()
            if i < chars.count && chars[i] == "," { i += 1 }
        }
        return out
    }
    func parseVal() throws -> NqonValue {
        skipTrivia()
        let c = chars[i]
        if c == "\"" { return .string(try parseStr()) }
        if c == "{" { i += 1; return .object(try parseEntries(true)) }
        if c == "[" {
            i += 1
            var arr: [NqonValue] = []
            while true {
                skipTrivia()
                if i < chars.count && chars[i] == "]" { i += 1; break }
                arr.append(try parseVal())
                skipTrivia()
                if i < chars.count && chars[i] == "," { i += 1 }
            }
            return .array(arr)
        }
        let start = i
        while i < chars.count && !" \t\n\r,=}{[]\"".contains(chars[i]) { i += 1 }
        let tok = String(chars[start..<i])
        if tok == "true" { return .bool(true) }
        if tok == "false" { return .bool(false) }
        if tok == "null" { return .nullValue }
        if let d = Double(tok) { return .number(d) }
        return .string(tok)
    }
    skipTrivia()
    if i < chars.count && chars[i] == "{" { i += 1; return try parseEntries(true) }
    return try parseEntries(false)
}
