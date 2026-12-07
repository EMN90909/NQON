// SPDX-License-Identifier: Apache-2.0
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;

public final class Nqon {
    public static final class NqonException extends RuntimeException {
        public NqonException(String msg) { super(msg); }
    }

    private final String s;
    private int i = 0;
    private int depth = 0;

    private Nqon(String s) { this.s = s; }

    public static Map<String, Object> parse(String text) {
        Nqon p = new Nqon(text);
        p.skipTrivia();
        Map<String, Object> res = (p.i < p.s.length() && p.s.charAt(p.i) == '{')
            ? p.parseObject(true)
            : p.parseEntries(false);
        p.skipTrivia();
        if (p.i != p.s.length()) throw new NqonException("trailing input");
        return res;
    }

    public static Map<String, Object> loadFile(Path path) throws IOException {
        return parse(Files.readString(path));
    }

    public static boolean validate(String text) {
        parse(text);
        return true;
    }

    private static boolean isBareStop(char c, char nxt) {
        if (c <= 0x20 || c == 0x7f) return true;
        if (c == '"' || c == '\\' || c == ',' || c == '=' || c == '{' || c == '}' || c == '[' || c == ']') return true;
        return c == '/' && (nxt == '/' || nxt == '*');
    }

    private void skipTrivia() {
        while (i < s.length()) {
            char c = s.charAt(i);
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u000b' || c == '\f') { i++; continue; }
            if (c == '/' && i + 1 < s.length()) {
                char nxt = s.charAt(i + 1);
                if (nxt == '/') {
                    i += 2;
                    while (i < s.length() && s.charAt(i) != '\n') i++;
                    continue;
                }
                if (nxt == '*') {
                    i += 2;
                    boolean closed = false;
                    while (i + 1 < s.length()) {
                        if (s.charAt(i) == '*' && s.charAt(i + 1) == '/') { i += 2; closed = true; break; }
                        i++;
                    }
                    if (!closed) throw new NqonException("unterminated block comment");
                    continue;
                }
            }
            break;
        }
    }

    private String parseString() {
        i++;
        StringBuilder out = new StringBuilder();
        while (i < s.length()) {
            char c = s.charAt(i++);
            if (c == '"') return out.toString();
            if (c < 0x20) throw new NqonException("control char in string");
            if (c == '\\') {
                if (i >= s.length()) throw new NqonException("unterminated escape");
                char e = s.charAt(i++);
                switch (e) {
                    case '"': out.append('"'); break;
                    case '\\': out.append('\\'); break;
                    case '/': out.append('/'); break;
                    case 'b': out.append('\b'); break;
                    case 'f': out.append('\f'); break;
                    case 'n': out.append('\n'); break;
                    case 'r': out.append('\r'); break;
                    case 't': out.append('\t'); break;
                    case 'u':
                        if (i + 4 > s.length()) throw new NqonException("incomplete unicode escape");
                        out.append((char) Integer.parseInt(s.substring(i, i + 4), 16));
                        i += 4;
                        break;
                    default: throw new NqonException("invalid escape");
                }
            } else {
                out.append(c);
            }
        }
        throw new NqonException("unterminated string");
    }

    private String parseKey() {
        if (s.charAt(i) == '"') return parseString();
        int start = i;
        char first = s.charAt(i);
        if (!((first >= 'A' && first <= 'Z') || (first >= 'a' && first <= 'z') || first == '_')) {
            throw new NqonException("expected key");
        }
        i++;
        while (i < s.length()) {
            char c = s.charAt(i);
            if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-') i++;
            else break;
        }
        return s.substring(start, i);
    }

    private Map<String, Object> parseObject(boolean explicit) {
        if (explicit) i++;
        return parseEntries(explicit);
    }

    private Map<String, Object> parseEntries(boolean explicit) {
        if (++depth > 32) throw new NqonException("max depth");
        Map<String, Object> out = new LinkedHashMap<>();
        while (true) {
            skipTrivia();
            if (!explicit && i >= s.length()) break;
            if (explicit && i < s.length() && s.charAt(i) == '}') { i++; break; }
            if (i >= s.length()) throw new NqonException("expected '}'");
            String k = parseKey();
            skipTrivia();
            if (i >= s.length()) throw new NqonException("expected '=' or '{'");
            Object v;
            if (s.charAt(i) == '=') { i++; v = parseValue(); }
            else if (s.charAt(i) == '{') { v = parseObject(true); }
            else throw new NqonException("expected '=' or '{'");
            if (out.containsKey(k)) throw new NqonException("duplicate key: " + k);
            out.put(k, v);
            int before = i;
            skipTrivia();
            if (i < s.length() && s.charAt(i) == ',') { i++; continue; }
            if (!explicit && i >= s.length()) break;
            if (explicit && i < s.length() && s.charAt(i) == '}') { i++; break; }
            if (i >= s.length() || i == before) throw new NqonException("expected separator");
        }
        depth--;
        return out;
    }

    private List<Object> parseArray() {
        if (++depth > 32) throw new NqonException("max depth");
        i++;
        List<Object> out = new ArrayList<>();
        while (true) {
            skipTrivia();
            if (i < s.length() && s.charAt(i) == ']') { i++; break; }
            if (i >= s.length()) throw new NqonException("expected ']'");
            out.add(parseValue());
            int before = i;
            skipTrivia();
            if (i < s.length() && s.charAt(i) == ',') { i++; continue; }
            if (i < s.length() && s.charAt(i) == ']') { i++; break; }
            if (i >= s.length() || i == before) throw new NqonException("expected separator");
        }
        depth--;
        return out;
    }

    private Object parseValue() {
        skipTrivia();
        if (i >= s.length()) throw new NqonException("expected value");
        char c = s.charAt(i);
        if (c == '"') return parseString();
        if (c == '{') return parseObject(true);
        if (c == '[') return parseArray();
        int start = i;
        while (i < s.length()) {
            char nxt = (i + 1 < s.length()) ? s.charAt(i + 1) : '\0';
            if (isBareStop(s.charAt(i), nxt)) break;
            i++;
        }
        if (i == start) throw new NqonException("expected value");
        String tok = s.substring(start, i);
        if (tok.equals("true")) return Boolean.TRUE;
        if (tok.equals("false")) return Boolean.FALSE;
        if (tok.equals("null")) return null;
        if (tok.matches("-?(?:0|[1-9]\\d*)(?:\\.\\d+)?(?:[eE][+-]?\\d+)?")) {
            double d = Double.parseDouble(tok);
            if (!Double.isFinite(d)) throw new NqonException("non-finite number");
            return d;
        }
        return tok;
    }
}
