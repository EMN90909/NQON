// SPDX-License-Identifier: Apache-2.0
import java.io.File

class NqonException(msg: String) : RuntimeException(msg)

class NqonParser(private val s: String) {
    private var i = 0
    private var depth = 0
    private val numRx = Regex("^-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?$")

    fun parse(): Map<String, Any?> {
        skipTrivia()
        val res = if (i < s.length && s[i] == '{') parseObject(true) else parseEntries(false)
        skipTrivia()
        if (i != s.length) throw NqonException("trailing input")
        return res
    }

    private fun isBareStop(c: Char, nxt: Char): Boolean {
        if (c.toInt() <= 0x20 || c.toInt() == 0x7f) return true
        if (c == '"' || c == '\\' || c == ',' || c == '=' || c == '{' || c == '}' || c == '[' || c == ']') return true
        return c == '/' && (nxt == '/' || nxt == '*')
    }

    private fun skipTrivia() {
        while (i < s.length) {
            val c = s[i]
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r') { i++; continue }
            if (c == '/' && i + 1 < s.length) {
                if (s[i + 1] == '/') { i += 2; while (i < s.length && s[i] != '\n') i++; continue }
                if (s[i + 1] == '*') {
                    i += 2; var closed = false
                    while (i + 1 < s.length) {
                        if (s[i] == '*' && s[i + 1] == '/') { i += 2; closed = true; break }
                        i++
                    }
                    if (!closed) throw NqonException("unterminated block comment")
                    continue
                }
            }
            break
        }
    }

    private fun parseString(): String {
        i++
        val sb = StringBuilder()
        while (i < s.length) {
            val c = s[i++]
            if (c == '"') return sb.toString()
            if (c == '\\') {
                val e = s[i++]
                when (e) {
                    '"', '\\', '/' -> sb.append(e)
                    'b' -> sb.append('\b')
                    'n' -> sb.append('\n')
                    'r' -> sb.append('\r')
                    't' -> sb.append('\t')
                    else -> throw NqonException("invalid escape")
                }
            } else sb.append(c)
        }
        throw NqonException("unterminated string")
    }

    private fun parseKey(): String {
        if (s[i] == '"') return parseString()
        val start = i
        i++
        while (i < s.length && (s[i].isLetterOrDigit() || s[i] == '_' || s[i] == '-')) i++
        return s.substring(start, i)
    }

    private fun parseObject(exp: Boolean): Map<String, Any?> { if (exp) i++; return parseEntries(exp) }

    private fun parseEntries(exp: Boolean): Map<String, Any?> {
        if (++depth > 32) throw NqonException("max depth")
        val out = linkedMapOf<String, Any?>()
        while (true) {
            skipTrivia()
            if (!exp && i >= s.length) break
            if (exp && i < s.length && s[i] == '}') { i++; break }
            val k = parseKey()
            skipTrivia()
            val v = when (s[i]) {
                '=' -> { i++; parseValue() }
                '{' -> parseObject(true)
                else -> throw NqonException("expected '=' or '{'")
            }
            if (out.containsKey(k)) throw NqonException("duplicate key")
            out[k] = v
            skipTrivia()
            if (i < s.length && s[i] == ',') i++
        }
        depth--
        return out
    }

    private fun parseArray(): List<Any?> {
        i++
        val out = mutableListOf<Any?>()
        while (true) {
            skipTrivia()
            if (i < s.length && s[i] == ']') { i++; break }
            out.add(parseValue())
            skipTrivia()
            if (i < s.length && s[i] == ',') i++
        }
        return out
    }

    private fun parseValue(): Any? {
        skipTrivia()
        val c = s[i]
        if (c == '"') return parseString()
        if (c == '{') return parseObject(true)
        if (c == '[') return parseArray()
        val start = i
        while (i < s.length) {
            val nxt = if (i + 1 < s.length) s[i + 1] else '\u0000'
            if (isBareStop(s[i], nxt)) break
            i++
        }
        val tok = s.substring(start, i)
        return when {
            tok == "true" -> true
            tok == "false" -> false
            tok == "null" -> null
            numRx.matches(tok) -> tok.toDouble()
            else -> tok
        }
    }
}

fun main(args: Array<String>) {
    val doc = NqonParser(File("examples/project-latest.nqon").readText()).parse()
    check(doc["name"] == "demo" && doc["version"] == ">" && doc["private"] == true)
    println("KOTLIN_BINDINGS_OK")
}
