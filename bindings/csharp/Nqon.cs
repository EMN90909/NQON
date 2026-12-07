// SPDX-License-Identifier: Apache-2.0
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Noqeri.Nqon;

public sealed class NqonException : Exception {
    public NqonException(string message) : base(message) {}
}

public sealed class NqonParser {
    private static readonly Regex NumberRx = new(@"^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$", RegexOptions.Compiled);
    private readonly string _s;
    private int _i;
    private int _depth;

    private NqonParser(string s) => _s = s;

    public static Dictionary<string, object?> Parse(string text) {
        var p = new NqonParser(text);
        p.SkipTrivia();
        var res = (p._i < p._s.Length && p._s[p._i] == '{') ? p.ParseObject(true) : p.ParseEntries(false);
        p.SkipTrivia();
        if (p._i != p._s.Length) throw new NqonException("trailing input");
        return res;
    }

    private static bool IsBareStop(char c, char nxt) {
        if (c <= 0x20 || c == 0x7f) return true;
        if (c is '"' or '\\' or ',' or '=' or '{' or '}' or '[' or ']') return true;
        return c == '/' && (nxt == '/' || nxt == '*');
    }

    private void SkipTrivia() {
        while (_i < _s.Length) {
            char c = _s[_i];
            if (c is ' ' or '\t' or '\n' or '\r' or '\v' or '\f') { _i++; continue; }
            if (c == '/' && _i + 1 < _s.Length) {
                if (_s[_i + 1] == '/') { _i += 2; while (_i < _s.Length && _s[_i] != '\n') _i++; continue; }
                if (_s[_i + 1] == '*') {
                    _i += 2; bool closed = false;
                    while (_i + 1 < _s.Length) {
                        if (_s[_i] == '*' && _s[_i + 1] == '/') { _i += 2; closed = true; break; }
                        _i++;
                    }
                    if (!closed) throw new NqonException("unterminated block comment");
                    continue;
                }
            }
            break;
        }
    }

    private string ParseString() {
        _i++;
        var sb = new StringBuilder();
        while (_i < _s.Length) {
            char c = _s[_i++];
            if (c == '"') return sb.ToString();
            if (c < 0x20) throw new NqonException("control char");
            if (c == '\\') {
                if (_i >= _s.Length) throw new NqonException("unterminated escape");
                char e = _s[_i++];
                switch (e) {
                    case '"': sb.Append('"'); break;
                    case '\\': sb.Append('\\'); break;
                    case '/': sb.Append('/'); break;
                    case 'b': sb.Append('\b'); break;
                    case 'f': sb.Append('\f'); break;
                    case 'n': sb.Append('\n'); break;
                    case 'r': sb.Append('\r'); break;
                    case 't': sb.Append('\t'); break;
                    case 'u':
                        if (_i + 4 > _s.Length) throw new NqonException("incomplete \\u");
                        sb.Append((char)int.Parse(_s.Substring(_i, 4), NumberStyles.HexNumber));
                        _i += 4;
                        break;
                    default: throw new NqonException("invalid escape");
                }
            } else sb.Append(c);
        }
        throw new NqonException("unterminated string");
    }

    private string ParseKey() {
        if (_s[_i] == '"') return ParseString();
        int start = _i;
        char f = _s[_i];
        if (!((f >= 'A' && f <= 'Z') || (f >= 'a' && f <= 'z') || f == '_')) throw new NqonException("expected key");
        _i++;
        while (_i < _s.Length && ((_s[_i] >= 'A' && _s[_i] <= 'Z') || (_s[_i] >= 'a' && _s[_i] <= 'z') || (_s[_i] >= '0' && _s[_i] <= '9') || _s[_i] is '_' or '-')) _i++;
        return _s[start.._i];
    }

    private Dictionary<string, object?> ParseObject(bool exp) { if (exp) _i++; return ParseEntries(exp); }

    private Dictionary<string, object?> ParseEntries(bool exp) {
        if (++_depth > 32) throw new NqonException("max depth");
        var d = new Dictionary<string, object?>();
        while (true) {
            SkipTrivia();
            if (!exp && _i >= _s.Length) break;
            if (exp && _i < _s.Length && _s[_i] == '}') { _i++; break; }
            if (_i >= _s.Length) throw new NqonException("expected '}'");
            var k = ParseKey();
            SkipTrivia();
            if (_i >= _s.Length) throw new NqonException("expected '=' or '{'");
            object? v;
            if (_s[_i] == '=') { _i++; v = ParseValue(); }
            else if (_s[_i] == '{') { v = ParseObject(true); }
            else throw new NqonException("expected '=' or '{'");
            if (!d.TryAdd(k, v)) throw new NqonException("duplicate key");
            int before = _i;
            SkipTrivia();
            if (_i < _s.Length && _s[_i] == ',') { _i++; continue; }
            if (!exp && _i >= _s.Length) break;
            if (exp && _i < _s.Length && _s[_i] == '}') { _i++; break; }
            if (_i >= _s.Length || _i == before) throw new NqonException("expected separator");
        }
        _depth--;
        return d;
    }

    private List<object?> ParseArray() {
        if (++_depth > 32) throw new NqonException("max depth");
        _i++;
        var list = new List<object?>();
        while (true) {
            SkipTrivia();
            if (_i < _s.Length && _s[_i] == ']') { _i++; break; }
            if (_i >= _s.Length) throw new NqonException("expected ']'");
            list.Add(ParseValue());
            int before = _i;
            SkipTrivia();
            if (_i < _s.Length && _s[_i] == ',') { _i++; continue; }
            if (_i < _s.Length && _s[_i] == ']') { _i++; break; }
            if (_i >= _s.Length || _i == before) throw new NqonException("expected separator");
        }
        _depth--;
        return list;
    }

    private object? ParseValue() {
        SkipTrivia();
        if (_i >= _s.Length) throw new NqonException("expected value");
        char c = _s[_i];
        if (c == '"') return ParseString();
        if (c == '{') return ParseObject(true);
        if (c == '[') return ParseArray();
        int start = _i;
        while (_i < _s.Length) {
            char nxt = _i + 1 < _s.Length ? _s[_i + 1] : '\0';
            if (IsBareStop(_s[_i], nxt)) break;
            _i++;
        }
        if (_i == start) throw new NqonException("expected value");
        string tok = _s[start.._i];
        if (tok == "true") return true;
        if (tok == "false") return false;
        if (tok == "null") return null;
        if (NumberRx.IsMatch(tok)) {
            double d = double.Parse(tok, CultureInfo.InvariantCulture);
            if (!double.IsFinite(d)) throw new NqonException("non-finite");
            return d;
        }
        return tok;
    }
}
