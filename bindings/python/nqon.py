# SPDX-License-Identifier: Apache-2.0
"""NQON (Noqeri Object Notation) parser, serializer, and .nqon import hook for Python."""

from __future__ import annotations

import importlib.abc
import importlib.machinery
import importlib.util
import json
import math
import os
import re
import sys
from pathlib import Path
from typing import Any, IO

_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]*$")
_NUMBER_RE = re.compile(r"^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?$")
_RESERVED = {"true", "false", "null"}
_UNICODE_WS = {
    0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x20, 0xA0, 0x1680,
    *range(0x2000, 0x200B), 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF,
}


class NqonDecodeError(ValueError):
    pass


def _is_bare_stop(ch: str, nxt: str) -> bool:
    code = ord(ch)
    if code <= 0x20 or code == 0x7F or (0x80 <= code <= 0x9F) or code in _UNICODE_WS:
        return True
    if ch in ('"', "\\", ",", "=", "{", "}", "[", "]"):
        return True
    if ch == "/" and nxt in ("/", "*"):
        return True
    return False


class _Parser:
    def __init__(self, text: str, source: str = "<nqon>") -> None:
        self.s = text
        self.n = len(text)
        self.i = 0
        self.source = source
        self.depth = 0

    def fail(self, msg: str) -> None:
        raise NqonDecodeError(f"{self.source}:{self.i}: {msg}")

    def skip_trivia(self) -> None:
        s, n = self.s, self.n
        while self.i < n:
            c = s[self.i]
            if ord(c) in _UNICODE_WS:
                self.i += 1
                continue
            if c == "/" and self.i + 1 < n:
                nxt = s[self.i + 1]
                if nxt == "/":
                    self.i += 2
                    while self.i < n and s[self.i] != "\n":
                        self.i += 1
                    continue
                if nxt == "*":
                    self.i += 2
                    closed = False
                    while self.i + 1 < n:
                        if s[self.i] == "*" and s[self.i + 1] == "/":
                            self.i += 2
                            closed = True
                            break
                        self.i += 1
                    if not closed:
                        self.fail("unterminated block comment")
                    continue
            break

    def parse_document(self) -> dict[str, Any]:
        self.skip_trivia()
        if self.i < self.n and self.s[self.i] == "{":
            val = self.parse_object(True)
        else:
            val = self.parse_entries(False)
        self.skip_trivia()
        if self.i < self.n:
            self.fail(f"unexpected {self.s[self.i]!r}")
        return val

    def parse_single_value(self) -> Any:
        self.skip_trivia()
        val = self.parse_value()
        self.skip_trivia()
        if self.i < self.n:
            self.fail(f"unexpected trailing {self.s[self.i]!r}")
        return val

    def parse_object(self, explicit: bool) -> dict[str, Any]:
        if explicit:
            if self.s[self.i] != "{":
                self.fail("expected '{'")
            self.i += 1
        return self.parse_entries(explicit)

    def parse_entries(self, explicit: bool) -> dict[str, Any]:
        self.depth += 1
        if self.depth > 32:
            self.fail("maximum nesting depth exceeded")
        out: dict[str, Any] = {}
        s, n = self.s, self.n
        while True:
            self.skip_trivia()
            if not explicit and self.i >= n:
                break
            if explicit and self.i < n and s[self.i] == "}":
                self.i += 1
                break
            if self.i >= n:
                self.fail("expected '}'")
            key = self.parse_key()
            self.skip_trivia()
            if self.i >= n:
                self.fail(f"expected '=' or '{{' after key {key!r}")
            if s[self.i] == "=":
                self.i += 1
                val = self.parse_value()
            elif s[self.i] == "{":
                val = self.parse_object(True)
            else:
                self.fail(f"expected '=' or '{{' after key {key!r}")
            if key in out:
                self.fail(f"duplicate key {key!r}")
            out[key] = val
            before = self.i
            self.skip_trivia()
            if self.i < n and s[self.i] == ",":
                self.i += 1
                continue
            if not explicit and self.i >= n:
                break
            if explicit and self.i < n and s[self.i] == "}":
                self.i += 1
                break
            if self.i >= n or self.i == before:
                self.fail("expected separator between entries")
        self.depth -= 1
        return out

    def parse_key(self) -> str:
        if self.s[self.i] == '"':
            return self.parse_string()
        start = self.i
        ch = self.s[self.i]
        if not (ch.isascii() and (ch.isalpha() or ch == "_")):
            self.fail("expected key")
        self.i += 1
        while self.i < self.n:
            c = self.s[self.i]
            if c.isascii() and (c.isalnum() or c in ("_", "-")):
                self.i += 1
            else:
                break
        return self.s[start:self.i]

    def parse_array(self) -> list[Any]:
        self.depth += 1
        if self.depth > 32:
            self.fail("maximum nesting depth exceeded")
        self.i += 1  # '['
        out: list[Any] = []
        s, n = self.s, self.n
        while True:
            self.skip_trivia()
            if self.i < n and s[self.i] == "]":
                self.i += 1
                break
            if self.i >= n:
                self.fail("expected ']'")
            out.append(self.parse_value())
            before = self.i
            self.skip_trivia()
            if self.i < n and s[self.i] == ",":
                self.i += 1
                continue
            if self.i < n and s[self.i] == "]":
                self.i += 1
                break
            if self.i >= n or self.i == before:
                self.fail("expected separator in array")
        self.depth -= 1
        return out

    def parse_value(self) -> Any:
        self.skip_trivia()
        if self.i >= self.n:
            self.fail("expected value")
        ch = self.s[self.i]
        if ch == '"':
            return self.parse_string()
        if ch == "{":
            return self.parse_object(True)
        if ch == "[":
            return self.parse_array()
        return self.parse_atom()

    def parse_string(self) -> str:
        self.i += 1  # '"'
        s, n = self.s, self.n
        chunks: list[str] = []
        start = self.i
        while self.i < n:
            ch = s[self.i]
            if ch == '"':
                chunks.append(s[start:self.i])
                self.i += 1
                return "".join(chunks)
            if ord(ch) < 0x20:
                self.fail("unescaped control character in string")
            if ch == "\\":
                chunks.append(s[start:self.i])
                self.i += 1
                if self.i >= n:
                    self.fail("unterminated escape")
                esc = s[self.i]
                self.i += 1
                simple = {'"': '"', "\\": "\\", "/": "/", "b": "\b", "f": "\f", "n": "\n", "r": "\r", "t": "\t"}
                if esc in simple:
                    chunks.append(simple[esc])
                elif esc == "u":
                    if self.i + 4 > n:
                        self.fail("incomplete \\u escape")
                    h1 = s[self.i:self.i + 4]
                    try:
                        code = int(h1, 16)
                    except ValueError:
                        self.fail("invalid \\u escape")
                    self.i += 4
                    if 0xD800 <= code <= 0xDBFF:
                        if self.i + 6 > n or s[self.i:self.i + 2] != "\\u":
                            self.fail("unpaired high surrogate")
                        h2 = s[self.i + 2:self.i + 6]
                        try:
                            low = int(h2, 16)
                        except ValueError:
                            self.fail("invalid low surrogate")
                        if not (0xDC00 <= low <= 0xDFFF):
                            self.fail("invalid surrogate pair")
                        self.i += 6
                        cp = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        chunks.append(chr(cp))
                    elif 0xDC00 <= code <= 0xDFFF:
                        self.fail("unpaired low surrogate")
                    else:
                        chunks.append(chr(code))
                else:
                    self.fail(f"invalid escape \\{esc}")
                start = self.i
            else:
                self.i += 1
        self.fail("unterminated string")
        return ""

    def parse_atom(self) -> Any:
        start = self.i
        s, n = self.s, self.n
        while self.i < n:
            nxt = s[self.i + 1] if self.i + 1 < n else ""
            if _is_bare_stop(s[self.i], nxt):
                break
            self.i += 1
        if self.i == start:
            self.fail("expected value")
        tok = s[start:self.i]
        if tok == "true":
            return True
        if tok == "false":
            return False
        if tok == "null":
            return None
        if _NUMBER_RE.match(tok):
            if "." in tok or "e" in tok or "E" in tok or tok == "-0":
                val = float(tok)
                if not math.isfinite(val):
                    self.fail(f"non-finite number: {tok}")
                return val
            return int(tok)
        return tok


def _is_bare_safe(s: str) -> bool:
    if not s or s in _RESERVED or _NUMBER_RE.match(s) or "//" in s or "/*" in s:
        return False
    for idx, ch in enumerate(s):
        nxt = s[idx + 1] if idx + 1 < len(s) else ""
        if _is_bare_stop(ch, nxt):
            return False
    return True


def _encode_key(k: str) -> str:
    return k if _IDENT_RE.match(k) else json.dumps(k, ensure_ascii=False)


def _encode_scalar(v: Any, compact: bool, depth: int, indent: str) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "null"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        if not math.isfinite(v):
            raise ValueError("NQON cannot encode non-finite float")
        return repr(v)
    if isinstance(v, str):
        return v if _is_bare_safe(v) else json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        if not v:
            return "[]"
        if compact:
            return "[" + " ".join(_encode_scalar(x, True, depth + 1, indent) for x in v) + "]"
        pad = indent * depth
        cpad = indent * (depth + 1)
        return "[\n" + "\n".join(f"{cpad}{_encode_scalar(x, False, depth + 1, indent)}" for x in v) + f"\n{pad}]"
    if isinstance(v, dict):
        return _encode_object(v, compact, depth, indent, True)
    raise TypeError(f"Object of type {type(v).__name__} is not NQON serializable")


def _encode_object(obj: dict[str, Any], compact: bool, depth: int, indent: str, braces: bool) -> str:
    if not obj:
        return "{}"
    if compact:
        body = " ".join(f"{_encode_key(k)}={_encode_scalar(v, True, depth + 1, indent)}" for k, v in obj.items())
        return f"{{{body}}}" if braces else body
    pad = indent * depth
    cpad = indent * (depth + (1 if braces else 0))
    lines = []
    for k, v in obj.items():
        if isinstance(v, dict):
            lines.append(f"{cpad}{_encode_key(k)} {_encode_object(v, False, depth + (1 if braces else 0), indent, True)}")
        else:
            lines.append(f"{cpad}{_encode_key(k)} = {_encode_scalar(v, False, depth + (1 if braces else 0), indent)}")
    return f"{{\n" + "\n".join(lines) + f"\n{pad}}}" if braces else "\n".join(lines)


def loads(s: str | bytes, source: str = "<nqon>") -> dict[str, Any]:
    if isinstance(s, (bytes, bytearray)):
        s = s.decode("utf-8")
    return _Parser(s, source).parse_document()


def load(fp: IO[str] | IO[bytes]) -> dict[str, Any]:
    return loads(fp.read(), getattr(fp, "name", "<nqon>"))


def parse_value(s: str | bytes, source: str = "<nqon>") -> Any:
    if isinstance(s, (bytes, bytearray)):
        s = s.decode("utf-8")
    return _Parser(s, source).parse_single_value()


def dumps(obj: dict[str, Any], *, compact: bool = False, indent: int | str = 4) -> str:
    if not isinstance(obj, dict):
        raise TypeError("NQON document must be a dict")
    ind = " " * indent if isinstance(indent, int) else indent
    body = _encode_object(obj, compact, 0, ind, False)
    return body if compact else (body + "\n" if body != "{}" else "{}\n")


def dump(obj: dict[str, Any], fp: IO[str], *, compact: bool = False, indent: int | str = 4) -> None:
    fp.write(dumps(obj, compact=compact, indent=indent))


def validate(s: str | bytes) -> bool:
    loads(s)
    return True


def to_json(s: str | bytes, *, indent: int | None = None) -> str:
    return json.dumps(loads(s), ensure_ascii=False, indent=indent)


def from_json(s: str | bytes, *, compact: bool = False, indent: int | str = 4) -> str:
    return dumps(json.loads(s), compact=compact, indent=indent)


def format(s: str | bytes, *, compact: bool = False, indent: int | str = 4) -> str:
    return dumps(loads(s), compact=compact, indent=indent)


class _NqonLoader(importlib.abc.Loader):
    def __init__(self, path: str) -> None:
        self.path = path

    def create_module(self, spec: Any) -> Any:
        return None

    def exec_module(self, module: Any) -> None:
        data = loads(Path(self.path).read_bytes(), source=self.path)
        module.__dict__["data"] = data
        for k, v in data.items():
            if k.isidentifier() and k not in module.__dict__:
                module.__dict__[k] = v


class _NqonFinder(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname: str, path: Any, target: Any = None) -> Any:
        name = fullname.rsplit(".", 1)[-1]
        search_dirs = list(path) if path else sys.path
        for d in search_dirs:
            candidate = os.path.join(d or ".", f"{name}.nqon")
            if os.path.isfile(candidate):
                return importlib.util.spec_from_loader(fullname, _NqonLoader(candidate), origin=candidate)
        return None


def install_import_hook() -> None:
    if not any(isinstance(f, _NqonFinder) for f in sys.meta_path):
        sys.meta_path.append(_NqonFinder())
