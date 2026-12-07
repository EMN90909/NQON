// SPDX-License-Identifier: Apache-2.0
package nqon

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"os"
	"regexp"
	"strconv"
	"unicode/utf16"
)

var numberRe = regexp.MustCompile(`^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$`)

type parser struct {
	s     string
	i     int
	depth int
}

func isBareStop(c byte, nxt byte) bool {
	if c <= 0x20 || c == 0x7f {
		return true
	}
	switch c {
	case '"', '\\', ',', '=', '{', '}', '[', ']':
		return true
	case '/':
		return nxt == '/' || nxt == '*'
	}
	return false
}

func (p *parser) skipTrivia() error {
	for p.i < len(p.s) {
		c := p.s[p.i]
		if c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' || c == '\f' {
			p.i++
			continue
		}
		if c == '/' && p.i+1 < len(p.s) {
			if p.s[p.i+1] == '/' {
				p.i += 2
				for p.i < len(p.s) && p.s[p.i] != '\n' {
					p.i++
				}
				continue
			}
			if p.s[p.i+1] == '*' {
				p.i += 2
				closed := false
				for p.i+1 < len(p.s) {
					if p.s[p.i] == '*' && p.s[p.i+1] == '/' {
						p.i += 2
						closed = true
						break
					}
					p.i++
				}
				if !closed {
					return errors.New("unterminated block comment")
				}
				continue
			}
		}
		break
	}
	return nil
}

func (p *parser) parseString() (string, error) {
	p.i++
	var out []byte
	for p.i < len(p.s) {
		c := p.s[p.i]
		p.i++
		if c == '"' {
			return string(out), nil
		}
		if c < 0x20 {
			return "", errors.New("control char in string")
		}
		if c == '\\' {
			if p.i >= len(p.s) {
				return "", errors.New("unterminated escape")
			}
			e := p.s[p.i]
			p.i++
			switch e {
			case '"', '\\', '/':
				out = append(out, e)
			case 'b':
				out = append(out, '\b')
			case 'f':
				out = append(out, '\f')
			case 'n':
				out = append(out, '\n')
			case 'r':
				out = append(out, '\r')
			case 't':
				out = append(out, '\t')
			case 'u':
				if p.i+4 > len(p.s) {
					return "", errors.New("incomplete unicode escape")
				}
				v, err := strconv.ParseUint(p.s[p.i:p.i+4], 16, 16)
				if err != nil {
					return "", err
				}
				p.i += 4
				r := rune(v)
				if utf16.IsSurrogate(r) && p.i+6 <= len(p.s) && p.s[p.i] == '\\' && p.s[p.i+1] == 'u' {
					v2, err2 := strconv.ParseUint(p.s[p.i+2:p.i+6], 16, 16)
					if err2 != nil {
						return "", err2
					}
					p.i += 6
					r = utf16.DecodeRune(r, rune(v2))
				}
				out = append(out, string(r)...)
			default:
				return "", fmt.Errorf("invalid escape \\%c", e)
			}
		} else {
			out = append(out, c)
		}
	}
	return "", errors.New("unterminated string")
}

func (p *parser) parseKey() (string, error) {
	if p.s[p.i] == '"' {
		return p.parseString()
	}
	start := p.i
	c := p.s[p.i]
	if !((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_') {
		return "", errors.New("expected key")
	}
	p.i++
	for p.i < len(p.s) {
		ch := p.s[p.i]
		if (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '_' || ch == '-' {
			p.i++
		} else {
			break
		}
	}
	return p.s[start:p.i], nil
}

func (p *parser) parseEntries(explicit bool) (map[string]any, error) {
	p.depth++
	if p.depth > 32 {
		return nil, errors.New("max depth")
	}
	out := make(map[string]any)
	for {
		if err := p.skipTrivia(); err != nil {
			return nil, err
		}
		if !explicit && p.i >= len(p.s) {
			break
		}
		if explicit && p.i < len(p.s) && p.s[p.i] == '}' {
			p.i++
			break
		}
		if p.i >= len(p.s) {
			return nil, errors.New("expected '}'")
		}
		k, err := p.parseKey()
		if err != nil {
			return nil, err
		}
		if err := p.skipTrivia(); err != nil {
			return nil, err
		}
		if p.i >= len(p.s) {
			return nil, errors.New("expected '=' or '{'")
		}
		var v any
		if p.s[p.i] == '=' {
			p.i++
			v, err = p.parseValue()
		} else if p.s[p.i] == '{' {
			p.i++
			v, err = p.parseEntries(true)
		} else {
			return nil, errors.New("expected '=' or '{'")
		}
		if err != nil {
			return nil, err
		}
		if _, exists := out[k]; exists {
			return nil, fmt.Errorf("duplicate key %q", k)
		}
		out[k] = v
		before := p.i
		if err := p.skipTrivia(); err != nil {
			return nil, err
		}
		if p.i < len(p.s) && p.s[p.i] == ',' {
			p.i++
			continue
		}
		if !explicit && p.i >= len(p.s) {
			break
		}
		if explicit && p.i < len(p.s) && p.s[p.i] == '}' {
			p.i++
			break
		}
		if p.i >= len(p.s) || p.i == before {
			return nil, errors.New("expected separator")
		}
	}
	p.depth--
	return out, nil
}

func (p *parser) parseArray() ([]any, error) {
	p.depth++
	if p.depth > 32 {
		return nil, errors.New("max depth")
	}
	p.i++
	out := make([]any, 0)
	for {
		if err := p.skipTrivia(); err != nil {
			return nil, err
		}
		if p.i < len(p.s) && p.s[p.i] == ']' {
			p.i++
			break
		}
		if p.i >= len(p.s) {
			return nil, errors.New("expected ']'")
		}
		v, err := p.parseValue()
		if err != nil {
			return nil, err
		}
		out = append(out, v)
		before := p.i
		if err := p.skipTrivia(); err != nil {
			return nil, err
		}
		if p.i < len(p.s) && p.s[p.i] == ',' {
			p.i++
			continue
		}
		if p.i < len(p.s) && p.s[p.i] == ']' {
			p.i++
			break
		}
		if p.i >= len(p.s) || p.i == before {
			return nil, errors.New("expected separator")
		}
	}
	p.depth--
	return out, nil
}

func (p *parser) parseValue() (any, error) {
	if err := p.skipTrivia(); err != nil {
		return nil, err
	}
	if p.i >= len(p.s) {
		return nil, errors.New("expected value")
	}
	switch p.s[p.i] {
	case '"':
		return p.parseString()
	case '{':
		p.i++
		return p.parseEntries(true)
	case '[':
		return p.parseArray()
	default:
		start := p.i
		for p.i < len(p.s) {
			var nxt byte
			if p.i+1 < len(p.s) {
				nxt = p.s[p.i+1]
			}
			if isBareStop(p.s[p.i], nxt) {
				break
			}
			p.i++
		}
		if p.i == start {
			return nil, errors.New("expected value")
		}
		tok := p.s[start:p.i]
		switch tok {
		case "true":
			return true, nil
		case "false":
			return false, nil
		case "null":
			return nil, nil
		}
		if numberRe.MatchString(tok) {
			f, err := strconv.ParseFloat(tok, 64)
			if err != nil || math.IsInf(f, 0) || math.IsNaN(f) {
				return nil, errors.New("invalid number")
			}
			return f, nil
		}
		return tok, nil
	}
}

func Parse(text string) (map[string]any, error) {
	p := &parser{s: text}
	if err := p.skipTrivia(); err != nil {
		return nil, err
	}
	var out map[string]any
	var err error
	if p.i < len(p.s) && p.s[p.i] == '{' {
		p.i++
		out, err = p.parseEntries(true)
	} else {
		out, err = p.parseEntries(false)
	}
	if err != nil {
		return nil, err
	}
	if err := p.skipTrivia(); err != nil {
		return nil, err
	}
	if p.i != len(p.s) {
		return nil, errors.New("trailing input")
	}
	return out, nil
}

func LoadFile(path string) (map[string]any, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return Parse(string(b))
}

func ToJSON(text string) ([]byte, error) {
	v, err := Parse(text)
	if err != nil {
		return nil, err
	}
	return json.Marshal(v)
}

func Validate(text string) error {
	_, err := Parse(text)
	return err
}
