// SPDX-License-Identifier: Apache-2.0
class NqonException implements Exception {
  final String message;
  NqonException(this.message);
  @override
  String toString() => 'NqonException: $message';
}

class NqonParser {
  static final _numRx = RegExp(r'^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$');
  final String _s;
  int _i = 0;
  int _depth = 0;

  NqonParser(this._s);

  static Map<String, dynamic> parse(String text) {
    final p = NqonParser(text);
    p._skipTrivia();
    final res = (p._i < p._s.length && p._s[p._i] == '{') ? p._parseObject(true) : p._parseEntries(false);
    p._skipTrivia();
    if (p._i != p._s.length) throw NqonException('trailing input');
    return res;
  }

  static bool _isBareStop(int c, int nxt) {
    if (c <= 0x20 || c == 0x7f) return true;
    if (c == 34 || c == 92 || c == 44 || c == 61 || c == 123 || c == 125 || c == 91 || c == 93) return true;
    return c == 47 && (nxt == 47 || nxt == 42);
  }

  void _skipTrivia() {
    while (_i < _s.length) {
      final c = _s.codeUnitAt(_i);
      if (c == 32 || c == 9 || c == 10 || c == 13 || c == 11 || c == 12) { _i++; continue; }
      if (c == 47 && _i + 1 < _s.length) {
        final nxt = _s.codeUnitAt(_i + 1);
        if (nxt == 47) { _i += 2; while (_i < _s.length && _s.codeUnitAt(_i) != 10) _i++; continue; }
        if (nxt == 42) {
          _i += 2;
          var closed = false;
          while (_i + 1 < _s.length) {
            if (_s.codeUnitAt(_i) == 42 && _s.codeUnitAt(_i + 1) == 47) { _i += 2; closed = true; break; }
            _i++;
          }
          if (!closed) throw NqonException('unterminated block comment');
          continue;
        }
      }
      break;
    }
  }

  String _parseString() {
    _i++;
    final sb = StringBuffer();
    while (_i < _s.length) {
      final c = _s.codeUnitAt(_i++);
      if (c == 34) return sb.toString();
      if (c < 0x20) throw NqonException('control char');
      if (c == 92) {
        if (_i >= _s.length) throw NqonException('unterminated escape');
        final e = _s[_i++];
        switch (e) {
          case '"': sb.write('"'); break;
          case '\\': sb.write('\\'); break;
          case '/': sb.write('/'); break;
          case 'b': sb.write('\b'); break;
          case 'f': sb.write('\f'); break;
          case 'n': sb.write('\n'); break;
          case 'r': sb.write('\r'); break;
          case 't': sb.write('\t'); break;
          case 'u':
            if (_i + 4 > _s.length) throw NqonException('incomplete \\u');
            sb.writeCharCode(int.parse(_s.substring(_i, _i + 4), radix: 16));
            _i += 4;
            break;
          default: throw NqonException('invalid escape');
        }
      } else {
        sb.writeCharCode(c);
      }
    }
    throw NqonException('unterminated string');
  }

  String _parseKey() {
    if (_s[_i] == '"') return _parseString();
    final start = _i;
    final f = _s.codeUnitAt(_i);
    if (!((f >= 65 && f <= 90) || (f >= 97 && f <= 122) || f == 95)) throw NqonException('expected key');
    _i++;
    while (_i < _s.length) {
      final c = _s.codeUnitAt(_i);
      if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95 || c == 45) _i++;
      else break;
    }
    return _s.substring(start, _i);
  }

  Map<String, dynamic> _parseObject(bool exp) { if (exp) _i++; return _parseEntries(exp); }

  Map<String, dynamic> _parseEntries(bool exp) {
    if (++_depth > 32) throw NqonException('max depth');
    final out = <String, dynamic>{};
    while (true) {
      _skipTrivia();
      if (!exp && _i >= _s.length) break;
      if (exp && _i < _s.length && _s[_i] == '}') { _i++; break; }
      if (_i >= _s.length) throw NqonException("expected '}'");
      final k = _parseKey();
      _skipTrivia();
      if (_i >= _s.length) throw NqonException("expected '=' or '{'");
      dynamic v;
      if (_s[_i] == '=') { _i++; v = _parseValue(); }
      else if (_s[_i] == '{') { v = _parseObject(true); }
      else throw NqonException("expected '=' or '{'");
      if (out.containsKey(k)) throw NqonException('duplicate key');
      out[k] = v;
      final before = _i;
      _skipTrivia();
      if (_i < _s.length && _s[_i] == ',') { _i++; continue; }
      if (!exp && _i >= _s.length) break;
      if (exp && _i < _s.length && _s[_i] == '}') { _i++; break; }
      if (_i >= _s.length || _i == before) throw NqonException('expected separator');
    }
    _depth--;
    return out;
  }

  List<dynamic> _parseArray() {
    if (++_depth > 32) throw NqonException('max depth');
    _i++;
    final out = <dynamic>[];
    while (true) {
      _skipTrivia();
      if (_i < _s.length && _s[_i] == ']') { _i++; break; }
      if (_i >= _s.length) throw NqonException("expected ']'");
      out.add(_parseValue());
      final before = _i;
      _skipTrivia();
      if (_i < _s.length && _s[_i] == ',') { _i++; continue; }
      if (_i < _s.length && _s[_i] == ']') { _i++; break; }
      if (_i >= _s.length || _i == before) throw NqonException('expected separator');
    }
    _depth--;
    return out;
  }

  dynamic _parseValue() {
    _skipTrivia();
    if (_i >= _s.length) throw NqonException('expected value');
    final c = _s[_i];
    if (c == '"') return _parseString();
    if (c == '{') return _parseObject(true);
    if (c == '[') return _parseArray();
    final start = _i;
    while (_i < _s.length) {
      final nxt = (_i + 1 < _s.length) ? _s.codeUnitAt(_i + 1) : 0;
      if (_isBareStop(_s.codeUnitAt(_i), nxt)) break;
      _i++;
    }
    if (_i == start) throw NqonException('expected value');
    final tok = _s.substring(start, _i);
    if (tok == 'true') return true;
    if (tok == 'false') return false;
    if (tok == 'null') return null;
    if (_numRx.hasMatch(tok)) return num.parse(tok);
    return tok;
  }
}
