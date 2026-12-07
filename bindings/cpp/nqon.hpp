// SPDX-License-Identifier: Apache-2.0
#pragma once

#include <cctype>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <map>
#include <sstream>
#include <stdexcept>
#include <string>
#include <variant>
#include <vector>

namespace nqon {

struct Error : public std::runtime_error {
    using std::runtime_error::runtime_error;
};

struct Value;
using Object = std::map<std::string, Value>;
using Array = std::vector<Value>;

struct Value {
    using Storage = std::variant<std::nullptr_t, bool, double, std::string, Array, Object>;
    Storage data{nullptr};

    Value() = default;
    Value(std::nullptr_t) : data(nullptr) {}
    Value(bool b) : data(b) {}
    Value(int i) : data(static_cast<double>(i)) {}
    Value(double d) : data(d) {}
    Value(const char* s) : data(std::string(s)) {}
    Value(std::string s) : data(std::move(s)) {}
    Value(Array a) : data(std::move(a)) {}
    Value(Object o) : data(std::move(o)) {}

    bool is_null() const { return std::holds_alternative<std::nullptr_t>(data); }
    bool is_bool() const { return std::holds_alternative<bool>(data); }
    bool is_number() const { return std::holds_alternative<double>(data); }
    bool is_string() const { return std::holds_alternative<std::string>(data); }
    bool is_array() const { return std::holds_alternative<Array>(data); }
    bool is_object() const { return std::holds_alternative<Object>(data); }

    bool as_bool() const { return std::get<bool>(data); }
    double as_number() const { return std::get<double>(data); }
    const std::string& as_string() const { return std::get<std::string>(data); }
    const Array& as_array() const { return std::get<Array>(data); }
    const Object& as_object() const { return std::get<Object>(data); }

    const Value& at(const std::string& key) const { return as_object().at(key); }
    const Value& at(std::size_t idx) const { return as_array().at(idx); }
};

namespace detail {

inline bool is_ws(unsigned char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' || c == '\f';
}

inline bool is_ident_start(unsigned char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
}

inline bool is_ident_char(unsigned char c) {
    return is_ident_start(c) || (c >= '0' && c <= '9') || c == '-';
}

inline bool is_bare_stop(char c, char nxt) {
    auto u = static_cast<unsigned char>(c);
    if (u <= 0x20 || u == 0x7f) return true;
    if (c == '"' || c == '\\' || c == ',' || c == '=' || c == '{' || c == '}' || c == '[' || c == ']') return true;
    if (c == '/' && (nxt == '/' || nxt == '*')) return true;
    return false;
}

inline bool is_number_tok(const std::string& t) {
    std::size_t i = 0, n = t.size();
    if (i < n && t[i] == '-') i++;
    if (i >= n || !std::isdigit(static_cast<unsigned char>(t[i]))) return false;
    if (t[i] == '0') i++;
    else while (i < n && std::isdigit(static_cast<unsigned char>(t[i]))) i++;
    if (i < n && t[i] == '.') {
        i++;
        if (i >= n || !std::isdigit(static_cast<unsigned char>(t[i]))) return false;
        while (i < n && std::isdigit(static_cast<unsigned char>(t[i]))) i++;
    }
    if (i < n && (t[i] == 'e' || t[i] == 'E')) {
        i++;
        if (i < n && (t[i] == '+' || t[i] == '-')) i++;
        if (i >= n || !std::isdigit(static_cast<unsigned char>(t[i]))) return false;
        while (i < n && std::isdigit(static_cast<unsigned char>(t[i]))) i++;
    }
    return i == n;
}

class Parser {
public:
    explicit Parser(const std::string& src) : s_(src) {}

    Value parse_document() {
        skip_trivia();
        Value v = (i_ < s_.size() && s_[i_] == '{') ? parse_object(true) : parse_entries(false);
        skip_trivia();
        if (i_ != s_.size()) throw Error("unexpected trailing input");
        return v;
    }

    Value parse_single_value() {
        skip_trivia();
        Value v = parse_value();
        skip_trivia();
        if (i_ != s_.size()) throw Error("unexpected trailing input");
        return v;
    }

private:
    const std::string& s_;
    std::size_t i_ = 0;
    int depth_ = 0;

    void skip_trivia() {
        while (i_ < s_.size()) {
            if (is_ws(static_cast<unsigned char>(s_[i_]))) { ++i_; continue; }
            if (s_[i_] == '/' && i_ + 1 < s_.size()) {
                if (s_[i_ + 1] == '/') {
                    i_ += 2;
                    while (i_ < s_.size() && s_[i_] != '\n') ++i_;
                    continue;
                }
                if (s_[i_ + 1] == '*') {
                    i_ += 2;
                    bool closed = false;
                    while (i_ + 1 < s_.size()) {
                        if (s_[i_] == '*' && s_[i_ + 1] == '/') { i_ += 2; closed = true; break; }
                        ++i_;
                    }
                    if (!closed) throw Error("unterminated block comment");
                    continue;
                }
            }
            break;
        }
    }

    std::string parse_string() {
        ++i_;
        std::string out;
        while (i_ < s_.size()) {
            char c = s_[i_++];
            if (c == '"') return out;
            if (static_cast<unsigned char>(c) < 0x20) throw Error("unescaped control char in string");
            if (c == '\\') {
                if (i_ >= s_.size()) throw Error("unterminated escape");
                char e = s_[i_++];
                switch (e) {
                    case '"': out += '"'; break;
                    case '\\': out += '\\'; break;
                    case '/': out += '/'; break;
                    case 'b': out += '\b'; break;
                    case 'f': out += '\f'; break;
                    case 'n': out += '\n'; break;
                    case 'r': out += '\r'; break;
                    case 't': out += '\t'; break;
                    case 'u': {
                        if (i_ + 4 > s_.size()) throw Error("incomplete \\u escape");
                        unsigned cp = std::stoul(s_.substr(i_, 4), nullptr, 16);
                        i_ += 4;
                        if (cp < 0x80) out += static_cast<char>(cp);
                        else if (cp < 0x800) {
                            out += static_cast<char>(0xc0 | (cp >> 6));
                            out += static_cast<char>(0x80 | (cp & 0x3f));
                        } else {
                            out += static_cast<char>(0xe0 | (cp >> 12));
                            out += static_cast<char>(0x80 | ((cp >> 6) & 0x3f));
                            out += static_cast<char>(0x80 | (cp & 0x3f));
                        }
                        break;
                    }
                    default: throw Error("invalid escape");
                }
            } else {
                out += c;
            }
        }
        throw Error("unterminated string");
    }

    std::string parse_key() {
        if (s_[i_] == '"') return parse_string();
        if (!is_ident_start(static_cast<unsigned char>(s_[i_]))) throw Error("expected key");
        std::size_t start = i_++;
        while (i_ < s_.size() && is_ident_char(static_cast<unsigned char>(s_[i_]))) ++i_;
        return s_.substr(start, i_ - start);
    }

    Value parse_object(bool explicit_braces) {
        if (explicit_braces) ++i_;
        return parse_entries(explicit_braces);
    }

    Value parse_entries(bool explicit_braces) {
        if (++depth_ > 32) throw Error("maximum nesting depth exceeded");
        Object out;
        while (true) {
            skip_trivia();
            if (!explicit_braces && i_ >= s_.size()) break;
            if (explicit_braces && i_ < s_.size() && s_[i_] == '}') { ++i_; break; }
            if (i_ >= s_.size()) throw Error("expected '}'");
            std::string k = parse_key();
            skip_trivia();
            if (i_ >= s_.size()) throw Error("expected '=' or '{'");
            Value v;
            if (s_[i_] == '=') { ++i_; v = parse_value(); }
            else if (s_[i_] == '{') { v = parse_object(true); }
            else throw Error("expected '=' or '{'");
            if (!out.emplace(std::move(k), std::move(v)).second) throw Error("duplicate key");
            std::size_t before = i_;
            skip_trivia();
            if (i_ < s_.size() && s_[i_] == ',') { ++i_; continue; }
            if (!explicit_braces && i_ >= s_.size()) break;
            if (explicit_braces && i_ < s_.size() && s_[i_] == '}') { ++i_; break; }
            if (i_ >= s_.size() || i_ == before) throw Error("expected separator");
        }
        --depth_;
        return Value(std::move(out));
    }

    Value parse_array() {
        if (++depth_ > 32) throw Error("maximum nesting depth exceeded");
        ++i_;
        Array out;
        while (true) {
            skip_trivia();
            if (i_ < s_.size() && s_[i_] == ']') { ++i_; break; }
            if (i_ >= s_.size()) throw Error("expected ']'");
            out.push_back(parse_value());
            std::size_t before = i_;
            skip_trivia();
            if (i_ < s_.size() && s_[i_] == ',') { ++i_; continue; }
            if (i_ < s_.size() && s_[i_] == ']') { ++i_; break; }
            if (i_ >= s_.size() || i_ == before) throw Error("expected separator in array");
        }
        --depth_;
        return Value(std::move(out));
    }

    Value parse_value() {
        skip_trivia();
        if (i_ >= s_.size()) throw Error("expected value");
        char c = s_[i_];
        if (c == '"') return Value(parse_string());
        if (c == '{') return parse_object(true);
        if (c == '[') return parse_array();
        std::size_t start = i_;
        while (i_ < s_.size()) {
            char nxt = (i_ + 1 < s_.size()) ? s_[i_ + 1] : '\0';
            if (is_bare_stop(s_[i_], nxt)) break;
            ++i_;
        }
        if (i_ == start) throw Error("expected value");
        std::string tok = s_.substr(start, i_ - start);
        if (tok == "true") return Value(true);
        if (tok == "false") return Value(false);
        if (tok == "null") return Value(nullptr);
        if (is_number_tok(tok)) {
            double d = std::stod(tok);
            if (!std::isfinite(d)) throw Error("non-finite number");
            return Value(d);
        }
        return Value(std::move(tok));
    }
};

inline std::string json_escape(const std::string& s) {
    std::string out = "\"";
    for (unsigned char c : s) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default: out += static_cast<char>(c); break;
        }
    }
    out += '"';
    return out;
}

inline void emit_json(const Value& v, std::ostringstream& os) {
    if (v.is_null()) os << "null";
    else if (v.is_bool()) os << (v.as_bool() ? "true" : "false");
    else if (v.is_number()) os << v.as_number();
    else if (v.is_string()) os << json_escape(v.as_string());
    else if (v.is_array()) {
        os << '[';
        const auto& a = v.as_array();
        for (std::size_t i = 0; i < a.size(); ++i) {
            if (i) os << ',';
            emit_json(a[i], os);
        }
        os << ']';
    } else if (v.is_object()) {
        os << '{';
        bool first = true;
        for (const auto& [k, val] : v.as_object()) {
            if (!first) os << ',';
            first = false;
            os << json_escape(k) << ':';
            emit_json(val, os);
        }
        os << '}';
    }
}

} // namespace detail

inline Value parse(const std::string& text) { return detail::Parser(text).parse_document(); }
inline Value parse_value(const std::string& text) { return detail::Parser(text).parse_single_value(); }
inline bool validate(const std::string& text) { parse(text); return true; }

inline Value load_file(const std::string& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw Error("cannot open file: " + path);
    std::ostringstream ss;
    ss << in.rdbuf();
    return parse(ss.str());
}

inline std::string to_json(const Value& v) {
    std::ostringstream os;
    detail::emit_json(v, os);
    return os.str();
}

} // namespace nqon
