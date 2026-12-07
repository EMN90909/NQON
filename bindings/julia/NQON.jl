# SPDX-License-Identifier: Apache-2.0
module NQON

export parse

function parse(text::AbstractString)
    s = String(text)
    n = ncodeunits(s)
    i = 1
    skip() = begin
        while i <= n
            c = s[i]
            if c in (' ', '\t', '\n', '\r')
                i = nextind(s, i)
            elseif c == '/' && nextind(s, i) <= n && s[nextind(s, i)] == '/'
                i = nextind(s, nextind(s, i))
                while i <= n && s[i] != '\n'; i = nextind(s, i); end
            else
                break
            end
        end
    end
    parse_str() = begin
        i = nextind(s, i)
        buf = IOBuffer()
        while i <= n
            c = s[i]; i = nextind(s, i)
            c == '"' && return String(take!(buf))
            c == '\\' ? (write(buf, s[i]); i = nextind(s, i)) : write(buf, c)
        end
        error("unterminated string")
    end
    parse_key() = s[i] == '"' ? parse_str() : begin
        start = i
        while i <= n && (isletter(s[i]) || isdigit(s[i]) || s[i] in ('_', '-')); i = nextind(s, i); end
        s[start:prevind(s, i)]
    end
    parse_entries(exp::Bool) = begin
        d = Dict{String, Any}()
        while true
            skip()
            !exp && i > n && break
            exp && i <= n && s[i] == '}' && (i = nextind(s, i); break)
            k = parse_key(); skip()
            v = s[i] == '=' ? (i = nextind(s, i); parse_val()) :
                s[i] == '{' ? (i = nextind(s, i); parse_entries(true)) : error("expected '=' or '{'")
            haskey(d, k) && error("duplicate key: $k")
            d[k] = v; skip()
            i <= n && s[i] == ',' && (i = nextind(s, i))
        end
        d
    end
    parse_val() = begin
        skip()
        c = s[i]
        c == '"' && return parse_str()
        c == '{' && (i = nextind(s, i); return parse_entries(true))
        c == '[' && begin
            i = nextind(s, i); arr = Any[]
            while true
                skip()
                i <= n && s[i] == ']' && (i = nextind(s, i); break)
                push!(arr, parse_val()); skip()
                i <= n && s[i] == ',' && (i = nextind(s, i))
            end
            return arr
        end
        start = i
        while i <= n && Int(s[i]) > 32 && !(s[i] in (',', '=', '{', '}', '[', ']', '"')); i = nextind(s, i); end
        tok = s[start:prevind(s, i)]
        tok == "true" && return true
        tok == "false" && return false
        tok == "null" && return nothing
        return tok
    end
    skip()
    i <= n && s[i] == '{' ? (i = nextind(s, i); parse_entries(true)) : parse_entries(false)
end

end
