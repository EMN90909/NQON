<?php
// SPDX-License-Identifier: Apache-2.0
declare(strict_types=1);

namespace Noqeri\Nqon;

final class NqonException extends \RuntimeException {}

final class Parser {
    private string $s;
    private int $n;
    private int $i = 0;
    private int $depth = 0;

    private function __construct(string $s) {
        $this->s = $s;
        $this->n = strlen($s);
    }

    public static function parse(string $text): array {
        $p = new self($text);
        $p->skipTrivia();
        $res = ($p->i < $p->n && $p->s[$p->i] === '{') ? $p->parseObject(true) : $p->parseEntries(false);
        $p->skipTrivia();
        if ($p->i !== $p->n) throw new NqonException('trailing input');
        return $res;
    }

    private static function isBareStop(string $c, string $nxt): bool {
        $o = ord($c);
        if ($o <= 0x20 || $o === 0x7f) return true;
        if ($c === '"' || $c === '\\' || $c === ',' || $c === '=' || $c === '{' || $c === '}' || $c === '[' || $c === ']') return true;
        return $c === '/' && ($nxt === '/' || $nxt === '*');
    }

    private function skipTrivia(): void {
        while ($this->i < $this->n) {
            $c = $this->s[$this->i];
            if ($c === ' ' || $c === "\t" || $c === "\n" || $c === "\r" || $c === "\v" || $c === "\f") {
                $this->i++;
                continue;
            }
            if ($c === '/' && $this->i + 1 < $this->n) {
                $nxt = $this->s[$this->i + 1];
                if ($nxt === '/') {
                    $this->i += 2;
                    while ($this->i < $this->n && $this->s[$this->i] !== "\n") $this->i++;
                    continue;
                }
                if ($nxt === '*') {
                    $this->i += 2;
                    $closed = false;
                    while ($this->i + 1 < $this->n) {
                        if ($this->s[$this->i] === '*' && $this->s[$this->i + 1] === '/') {
                            $this->i += 2;
                            $closed = true;
                            break;
                        }
                        $this->i++;
                    }
                    if (!$closed) throw new NqonException('unterminated block comment');
                    continue;
                }
            }
            break;
        }
    }

    private function parseString(): string {
        $this->i++;
        $out = '';
        while ($this->i < $this->n) {
            $c = $this->s[$this->i++];
            if ($c === '"') return $out;
            if (ord($c) < 0x20) throw new NqonException('control char in string');
            if ($c === '\\') {
                if ($this->i >= $this->n) throw new NqonException('unterminated escape');
                $e = $this->s[$this->i++];
                switch ($e) {
                    case '"': $out .= '"'; break;
                    case '\\': $out .= '\\'; break;
                    case '/': $out .= '/'; break;
                    case 'b': $out .= "\x08"; break;
                    case 'f': $out .= "\f"; break;
                    case 'n': $out .= "\n"; break;
                    case 'r': $out .= "\r"; break;
                    case 't': $out .= "\t"; break;
                    case 'u':
                        if ($this->i + 4 > $this->n) throw new NqonException('incomplete unicode escape');
                        $cp = hexdec(substr($this->s, $this->i, 4));
                        $this->i += 4;
                        $out .= mb_chr((int)$cp, 'UTF-8');
                        break;
                    default: throw new NqonException('invalid escape');
                }
            } else {
                $out .= $c;
            }
        }
        throw new NqonException('unterminated string');
    }

    private function parseKey(): string {
        if ($this->s[$this->i] === '"') return $this->parseString();
        $start = $this->i;
        $f = $this->s[$this->i];
        if (!ctype_alpha($f) && $f !== '_') throw new NqonException('expected key');
        $this->i++;
        while ($this->i < $this->n && (ctype_alnum($this->s[$this->i]) || $this->s[$this->i] === '_' || $this->s[$this->i] === '-')) {
            $this->i++;
        }
        return substr($this->s, $start, $this->i - $start);
    }

    private function parseObject(bool $exp): array {
        if ($exp) $this->i++;
        return $this->parseEntries($exp);
    }

    private function parseEntries(bool $exp): array {
        if (++$this->depth > 32) throw new NqonException('max depth');
        $out = [];
        while (true) {
            $this->skipTrivia();
            if (!$exp && $this->i >= $this->n) break;
            if ($exp && $this->i < $this->n && $this->s[$this->i] === '}') { $this->i++; break; }
            if ($this->i >= $this->n) throw new NqonException("expected '}'");
            $k = $this->parseKey();
            $this->skipTrivia();
            if ($this->i >= $this->n) throw new NqonException("expected '=' or '{'");
            if ($this->s[$this->i] === '=') { $this->i++; $v = $this->parseValue(); }
            elseif ($this->s[$this->i] === '{') { $v = $this->parseObject(true); }
            else throw new NqonException("expected '=' or '{'");
            if (array_key_exists($k, $out)) throw new NqonException("duplicate key: $k");
            $out[$k] = $v;
            $before = $this->i;
            $this->skipTrivia();
            if ($this->i < $this->n && $this->s[$this->i] === ',') { $this->i++; continue; }
            if (!$exp && $this->i >= $this->n) break;
            if ($exp && $this->i < $this->n && $this->s[$this->i] === '}') { $this->i++; break; }
            if ($this->i >= $this->n || $this->i === $before) throw new NqonException('expected separator');
        }
        $this->depth--;
        return $out;
    }

    private function parseArray(): array {
        if (++$this->depth > 32) throw new NqonException('max depth');
        $this->i++;
        $out = [];
        while (true) {
            $this->skipTrivia();
            if ($this->i < $this->n && $this->s[$this->i] === ']') { $this->i++; break; }
            if ($this->i >= $this->n) throw new NqonException("expected ']'");
            $out[] = $this->parseValue();
            $before = $this->i;
            $this->skipTrivia();
            if ($this->i < $this->n && $this->s[$this->i] === ',') { $this->i++; continue; }
            if ($this->i < $this->n && $this->s[$this->i] === ']') { $this->i++; break; }
            if ($this->i >= $this->n || $this->i === $before) throw new NqonException('expected separator');
        }
        $this->depth--;
        return $out;
    }

    private function parseValue(): mixed {
        $this->skipTrivia();
        if ($this->i >= $this->n) throw new NqonException('expected value');
        $c = $this->s[$this->i];
        if ($c === '"') return $this->parseString();
        if ($c === '{') return $this->parseObject(true);
        if ($c === '[') return $this->parseArray();
        $start = $this->i;
        while ($this->i < $this->n) {
            $nxt = ($this->i + 1 < $this->n) ? $this->s[$this->i + 1] : '';
            if (self::isBareStop($this->s[$this->i], $nxt)) break;
            $this->i++;
        }
        if ($this->i === $start) throw new NqonException('expected value');
        $tok = substr($this->s, $start, $this->i - $start);
        if ($tok === 'true') return true;
        if ($tok === 'false') return false;
        if ($tok === 'null') return null;
        if (preg_match('/^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$/', $tok)) {
            $f = (float)$tok;
            if (!is_finite($f)) throw new NqonException('non-finite number');
            return (strpos($tok, '.') === false && stripos($tok, 'e') === false && $tok !== '-0') ? (int)$tok : $f;
        }
        return $tok;
    }
}

function parse(string $text): array { return Parser::parse($text); }
function to_json(string $text): string { return json_encode(parse($text), JSON_THROW_ON_ERROR); }
function validate(string $text): bool { parse($text); return true; }
