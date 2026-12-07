// SPDX-License-Identifier: Apache-2.0
use std::collections::BTreeMap;
use std::fmt;

#[derive(Debug, Clone, PartialEq)]
pub enum Value {
    Null,
    Bool(bool),
    Number(f64),
    String(String),
    Array(Vec<Value>),
    Object(BTreeMap<String, Value>),
}

#[derive(Debug, Clone)]
pub struct Error(pub String);

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.0)
    }
}
impl std::error::Error for Error {}

impl Value {
    pub fn as_str(&self) -> Option<&str> {
        match self { Value::String(s) => Some(s), _ => None }
    }
    pub fn as_bool(&self) -> Option<bool> {
        match self { Value::Bool(b) => Some(*b), _ => None }
    }
    pub fn as_f64(&self) -> Option<f64> {
        match self { Value::Number(n) => Some(*n), _ => None }
    }
    pub fn as_array(&self) -> Option<&Vec<Value>> {
        match self { Value::Array(a) => Some(a), _ => None }
    }
    pub fn as_object(&self) -> Option<&BTreeMap<String, Value>> {
        match self { Value::Object(o) => Some(o), _ => None }
    }
    pub fn get(&self, k: &str) -> Option<&Value> {
        self.as_object().and_then(|o| o.get(k))
    }
}

fn is_bare_stop(b: u8, nxt: Option<u8>) -> bool {
    if b <= 0x20 || b == 0x7f { return true; }
    if matches!(b, b'"' | b'\\' | b',' | b'=' | b'{' | b'}' | b'[' | b']') { return true; }
    if b == b'/' && matches!(nxt, Some(b'/') | Some(b'*')) { return true; }
    false
}

fn is_number_tok(s: &str) -> bool {
    let b = s.as_bytes();
    let mut i = 0;
    if i < b.len() && b[i] == b'-' { i += 1; }
    if i >= b.len() || !b[i].is_ascii_digit() { return false; }
    if b[i] == b'0' { i += 1; } else { while i < b.len() && b[i].is_ascii_digit() { i += 1; } }
    if i < b.len() && b[i] == b'.' {
        i += 1;
        if i >= b.len() || !b[i].is_ascii_digit() { return false; }
        while i < b.len() && b[i].is_ascii_digit() { i += 1; }
    }
    if i < b.len() && (b[i] == b'e' || b[i] == b'E') {
        i += 1;
        if i < b.len() && (b[i] == b'+' || b[i] == b'-') { i += 1; }
        if i >= b.len() || !b[i].is_ascii_digit() { return false; }
        while i < b.len() && b[i].is_ascii_digit() { i += 1; }
    }
    i == b.len()
}

struct Parser<'a> {
    s: &'a [u8],
    i: usize,
    depth: usize,
}

impl<'a> Parser<'a> {
    fn skip_trivia(&mut self) -> Result<(), Error> {
        while self.i < self.s.len() {
            let c = self.s[self.i];
            if matches!(c, b' ' | b'\t' | b'\n' | b'\r' | 0x0b | 0x0c) { self.i += 1; continue; }
            if c == b'/' && self.i + 1 < self.s.len() {
                if self.s[self.i + 1] == b'/' {
                    self.i += 2;
                    while self.i < self.s.len() && self.s[self.i] != b'\n' { self.i += 1; }
                    continue;
                }
                if self.s[self.i + 1] == b'*' {
                    self.i += 2;
                    let mut closed = false;
                    while self.i + 1 < self.s.len() {
                        if self.s[self.i] == b'*' && self.s[self.i + 1] == b'/' { self.i += 2; closed = true; break; }
                        self.i += 1;
                    }
                    if !closed { return Err(Error("unterminated block comment".into())); }
                    continue;
                }
            }
            break;
        }
        Ok(())
    }

    fn parse_string(&mut self) -> Result<String, Error> {
        self.i += 1;
        let mut out = String::new();
        while self.i < self.s.len() {
            let c = self.s[self.i];
            self.i += 1;
            if c == b'"' { return Ok(out); }
            if c < 0x20 { return Err(Error("control char in string".into())); }
            if c == b'\\' {
                if self.i >= self.s.len() { return Err(Error("unterminated escape".into())); }
                let e = self.s[self.i];
                self.i += 1;
                match e {
                    b'"' => out.push('"'),
                    b'\\' => out.push('\\'),
                    b'/' => out.push('/'),
                    b'b' => out.push('\x08'),
                    b'f' => out.push('\x0c'),
                    b'n' => out.push('\n'),
                    b'r' => out.push('\r'),
                    b't' => out.push('\t'),
                    b'u' => {
                        if self.i + 4 > self.s.len() { return Err(Error("incomplete \\u".into())); }
                        let hex = std::str::from_utf8(&self.s[self.i..self.i + 4]).map_err(|_| Error("bad utf8".into()))?;
                        let cp = u32::from_str_radix(hex, 16).map_err(|_| Error("bad hex".into()))?;
                        self.i += 4;
                        out.push(char::from_u32(cp).ok_or_else(|| Error("bad codepoint".into()))?);
                    }
                    _ => return Err(Error("invalid escape".into())),
                }
            } else if c < 0x80 {
                out.push(c as char);
            } else {
                let start = self.i - 1;
                while self.i < self.s.len() && (self.s[self.i] & 0xc0) == 0x80 { self.i += 1; }
                let seg = std::str::from_utf8(&self.s[start..self.i]).map_err(|_| Error("invalid utf8".into()))?;
                out.push_str(seg);
            }
        }
        Err(Error("unterminated string".into()))
    }

    fn parse_key(&mut self) -> Result<String, Error> {
        if self.s[self.i] == b'"' { return self.parse_string(); }
        let start = self.i;
        let first = self.s[self.i];
        if !(first.is_ascii_alphabetic() || first == b'_') { return Err(Error("expected key".into())); }
        self.i += 1;
        while self.i < self.s.len() && (self.s[self.i].is_ascii_alphanumeric() || self.s[self.i] == b'_' || self.s[self.i] == b'-') {
            self.i += 1;
        }
        Ok(String::from_utf8_lossy(&self.s[start..self.i]).into_owned())
    }

    fn parse_entries(&mut self, explicit: bool) -> Result<Value, Error> {
        self.depth += 1;
        if self.depth > 32 { return Err(Error("max depth".into())); }
        let mut out = BTreeMap::new();
        loop {
            self.skip_trivia()?;
            if !explicit && self.i >= self.s.len() { break; }
            if explicit && self.i < self.s.len() && self.s[self.i] == b'}' { self.i += 1; break; }
            if self.i >= self.s.len() { return Err(Error("expected '}'".into())); }
            let k = self.parse_key()?;
            self.skip_trivia()?;
            if self.i >= self.s.len() { return Err(Error("expected '=' or '{'".into())); }
            let v = if self.s[self.i] == b'=' {
                self.i += 1;
                self.parse_value()?
            } else if self.s[self.i] == b'{' {
                self.i += 1;
                self.parse_entries(true)?
            } else {
                return Err(Error("expected '=' or '{'".into()));
            };
            if out.insert(k, v).is_some() { return Err(Error("duplicate key".into())); }
            let before = self.i;
            self.skip_trivia()?;
            if self.i < self.s.len() && self.s[self.i] == b',' { self.i += 1; continue; }
            if !explicit && self.i >= self.s.len() { break; }
            if explicit && self.i < self.s.len() && self.s[self.i] == b'}' { self.i += 1; break; }
            if self.i >= self.s.len() || self.i == before { return Err(Error("expected separator".into())); }
        }
        self.depth -= 1;
        Ok(Value::Object(out))
    }

    fn parse_array(&mut self) -> Result<Value, Error> {
        self.depth += 1;
        if self.depth > 32 { return Err(Error("max depth".into())); }
        self.i += 1;
        let mut out = Vec::new();
        loop {
            self.skip_trivia()?;
            if self.i < self.s.len() && self.s[self.i] == b']' { self.i += 1; break; }
            if self.i >= self.s.len() { return Err(Error("expected ']'".into())); }
            out.push(self.parse_value()?);
            let before = self.i;
            self.skip_trivia()?;
            if self.i < self.s.len() && self.s[self.i] == b',' { self.i += 1; continue; }
            if self.i < self.s.len() && self.s[self.i] == b']' { self.i += 1; break; }
            if self.i >= self.s.len() || self.i == before { return Err(Error("expected separator".into())); }
        }
        self.depth -= 1;
        Ok(Value::Array(out))
    }

    fn parse_value(&mut self) -> Result<Value, Error> {
        self.skip_trivia()?;
        if self.i >= self.s.len() { return Err(Error("expected value".into())); }
        match self.s[self.i] {
            b'"' => Ok(Value::String(self.parse_string()?)),
            b'{' => { self.i += 1; self.parse_entries(true) }
            b'[' => self.parse_array(),
            _ => {
                let start = self.i;
                while self.i < self.s.len() {
                    let nxt = self.s.get(self.i + 1).copied();
                    if is_bare_stop(self.s[self.i], nxt) { break; }
                    self.i += 1;
                }
                if self.i == start { return Err(Error("expected value".into())); }
                let tok = std::str::from_utf8(&self.s[start..self.i]).map_err(|_| Error("bad utf8".into()))?;
                match tok {
                    "true" => Ok(Value::Bool(true)),
                    "false" => Ok(Value::Bool(false)),
                    "null" => Ok(Value::Null),
                    _ if is_number_tok(tok) => {
                        let n: f64 = tok.parse().map_err(|_| Error("bad number".into()))?;
                        if !n.is_finite() { return Err(Error("non-finite".into())); }
                        Ok(Value::Number(n))
                    }
                    _ => Ok(Value::String(tok.to_string())),
                }
            }
        }
    }
}

pub fn parse(text: &str) -> Result<Value, Error> {
    let mut p = Parser { s: text.as_bytes(), i: 0, depth: 0 };
    p.skip_trivia()?;
    let v = if p.i < p.s.len() && p.s[p.i] == b'{' {
        p.i += 1;
        p.parse_entries(true)?
    } else {
        p.parse_entries(false)?
    };
    p.skip_trivia()?;
    if p.i != p.s.len() { return Err(Error("trailing input".into())); }
    Ok(v)
}

pub fn validate(text: &str) -> Result<(), Error> {
    parse(text).map(|_| ())
}
