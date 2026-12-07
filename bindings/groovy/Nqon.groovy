// SPDX-License-Identifier: Apache-2.0
class NqonGroovy {
    static Map<String, Object> parse(String text) {
        int i = 0, n = text.length()
        def skip = {
            while (i < n) {
                char c = text.charAt(i)
                if (c == ' ' || c == '\t' || c == '\n' || c == '\r') { i++; continue }
                if (c == '/' && i + 1 < n && text.charAt(i + 1) == '/') {
                    i += 2; while (i < n && text.charAt(i) != '\n') i++; continue
                }
                break
            }
        }
        def parseStr = {
            i++; def sb = new StringBuilder()
            while (i < n) {
                char c = text.charAt(i++)
                if (c == '"') return sb.toString()
                if (c == '\\') { sb.append(text.charAt(i++)) } else sb.append(c)
            }
            throw new RuntimeException('unterminated string')
        }
        def parseKey = {
            if (text.charAt(i) == '"') return parseStr()
            int start = i
            while (i < n && (Character.isLetterOrDigit(text.charAt(i)) || text.charAt(i) == '_' || text.charAt(i) == '-')) i++
            return text.substring(start, i)
        }
        def parseVal, parseEntries
        parseEntries = { boolean exp ->
            def out = [:]
            while (true) {
                skip()
                if (!exp && i >= n) break
                if (exp && i < n && text.charAt(i) == '}') { i++; break }
                def k = parseKey()
                skip()
                def v
                if (text.charAt(i) == '=') { i++; v = parseVal() }
                else if (text.charAt(i) == '{') { i++; v = parseEntries(true) }
                else throw new RuntimeException("expected '=' or '{'")
                if (out.containsKey(k)) throw new RuntimeException("duplicate key: $k")
                out[k] = v
                skip()
                if (i < n && text.charAt(i) == ',') i++
            }
            return out
        }
        parseVal = {
            skip()
            char c = text.charAt(i)
            if (c == '"') return parseStr()
            if (c == '{') { i++; return parseEntries(true) }
            if (c == '[') {
                i++; def arr = []
                while (true) {
                    skip()
                    if (i < n && text.charAt(i) == ']') { i++; break }
                    arr << parseVal()
                    skip()
                    if (i < n && text.charAt(i) == ',') i++
                }
                return arr
            }
            int start = i
            while (i < n) {
                char ch = text.charAt(i)
                if (ch <= ' ' || ch == ',' || ch == '=' || ch == '{' || ch == '}' || ch == '[' || ch == ']' || ch == '"') break
                i++
            }
            def tok = text.substring(start, i)
            if (tok == 'true') return true
            if (tok == 'false') return false
            if (tok == 'null') return null
            return tok
        }
        skip()
        return (i < n && text.charAt(i) == '{') ? { i++; parseEntries(true) }() : parseEntries(false)
    }

    static void main(String[] args) {
        def doc = parse(new File('examples/project-latest.nqon').text)
        assert doc.name == 'demo' && doc.version == '>' && doc.private == true
        assert doc.packages.forge == '>' && doc.platforms[1] == 'windows'
        println 'GROOVY_BINDINGS_OK'
    }
}
