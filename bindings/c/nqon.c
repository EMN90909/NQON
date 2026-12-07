/* SPDX-License-Identifier: Apache-2.0 */
#include "nqon.h"
#if defined(__wasm__) && !defined(__wasi__)
static int nq_memcmp(const void *a, const void *b, size_t n) {
    const unsigned char *p = (const unsigned char *)a, *q = (const unsigned char *)b;
    for (size_t i = 0; i < n; i++) if (p[i] != q[i]) return p[i] - q[i];
    return 0;
}
static const void *nq_memchr(const void *s, int c, size_t n) {
    const unsigned char *p = (const unsigned char *)s;
    for (size_t i = 0; i < n; i++) if (p[i] == (unsigned char)c) return p + i;
    return NULL;
}
#define memcmp nq_memcmp
#define memchr nq_memchr
#else
#include <string.h>
#endif

#define NQON_MAX_DEPTH 64

static const uint8_t WS_ASCII[256] = {
    [' '] = 1, ['\t'] = 1, ['\n'] = 1, ['\r'] = 1, ['\v'] = 1, ['\f'] = 1
};

static const uint8_t IDENT_ASCII[256] = {
    ['0']=1,['1']=1,['2']=1,['3']=1,['4']=1,['5']=1,['6']=1,['7']=1,['8']=1,['9']=1,
    ['A']=1,['B']=1,['C']=1,['D']=1,['E']=1,['F']=1,['G']=1,['H']=1,['I']=1,['J']=1,
    ['K']=1,['L']=1,['M']=1,['N']=1,['O']=1,['P']=1,['Q']=1,['R']=1,['S']=1,['T']=1,
    ['U']=1,['V']=1,['W']=1,['X']=1,['Y']=1,['Z']=1,
    ['a']=1,['b']=1,['c']=1,['d']=1,['e']=1,['f']=1,['g']=1,['h']=1,['i']=1,['j']=1,
    ['k']=1,['l']=1,['m']=1,['n']=1,['o']=1,['p']=1,['q']=1,['r']=1,['s']=1,['t']=1,
    ['u']=1,['v']=1,['w']=1,['x']=1,['y']=1,['z']=1,
    ['_']=1,['-']=1
};

static inline int is_ident_start(unsigned char c) {
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
}

static inline int is_digit(unsigned char c) {
    return c >= '0' && c <= '9';
}

/* Lookup table: 1 = valid bare atom ASCII char, 0 = delimiter/control/quote/backslash */
static const uint8_t ATOM_ASCII[256] = {
    /* 0x00..0x1F */ 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
    /* 0x20..0x2F */ 0,1,0,1,1,1,1,1,1,1,1,1,0,1,1,1,
    /* 0x30..0x3F */ 1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,
    /* 0x40..0x4F */ 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,
    /* 0x50..0x5F */ 1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,
    /* 0x60..0x6F */ 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,
    /* 0x70..0x7F */ 1,1,1,1,1,1,1,1,1,1,1,0,1,0,1,0,
    /* 0x80..0xFF */ 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,
                     1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,
                     1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,
                     1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1, 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
};

static inline size_t skip_trivia(const char *s, size_t len, size_t i, int *err) {
    while (i < len) {
        unsigned char c = (unsigned char)s[i];
        if (WS_ASCII[c]) { i++; continue; }
        if (__builtin_expect(c == '/' && i + 1 < len, 0)) {
            char nxt = s[i + 1];
            if (nxt == '/') {
                i += 2;
                const char *nl = (const char *)memchr(s + i, '\n', len - i);
                i = nl ? (size_t)(nl - s) : len;
                continue;
            }
            if (nxt == '*') {
                i += 2;
                int closed = 0;
                while (i + 1 < len) {
                    if (s[i] == '*' && s[i + 1] == '/') { i += 2; closed = 1; break; }
                    i++;
                }
                if (!closed) { *err = NQON_ERR_SYNTAX; return len; }
                continue;
            }
        }
        break;
    }
    return i;
}

static inline size_t scan_quoted(const char *s, size_t len, size_t i, int *err) {
    i++; /* '"' */
    while (i < len) {
        unsigned char c = (unsigned char)s[i];
        if (c == '"') return i + 1;
        if (__builtin_expect(c < 0x20, 0)) { *err = NQON_ERR_SYNTAX; return len; }
        if (__builtin_expect(c == '\\', 0)) {
            i++;
            if (i >= len) { *err = NQON_ERR_SYNTAX; return len; }
            char e = s[i++];
            if (e == 'u') {
                if (i + 4 > len) { *err = NQON_ERR_SYNTAX; return len; }
                for (int k = 0; k < 4; k++) {
                    unsigned char h = (unsigned char)s[i + k];
                    if (!((h >= '0' && h <= '9') || (h >= 'A' && h <= 'F') || (h >= 'a' && h <= 'f'))) {
                        *err = NQON_ERR_SYNTAX;
                        return len;
                    }
                }
                i += 4;
            } else if (e != '"' && e != '\\' && e != '/' && e != 'b' && e != 'f' && e != 'n' && e != 'r' && e != 't') {
                *err = NQON_ERR_SYNTAX;
                return len;
            }
        } else {
            i++;
        }
    }
    *err = NQON_ERR_SYNTAX;
    return len;
}

static inline int is_number_slice(const char *s, size_t a, size_t b) {
    size_t i = a;
    if (i < b && s[i] == '-') i++;
    if (i >= b || !is_digit((unsigned char)s[i])) return 0;
    if (s[i] == '0') i++;
    else while (i < b && is_digit((unsigned char)s[i])) i++;
    if (i < b && s[i] == '.') {
        i++;
        if (i >= b || !is_digit((unsigned char)s[i])) return 0;
        while (i < b && is_digit((unsigned char)s[i])) i++;
    }
    if (i < b && (s[i] == 'e' || s[i] == 'E')) {
        i++;
        if (i < b && (s[i] == '+' || s[i] == '-')) i++;
        if (i >= b || !is_digit((unsigned char)s[i])) return 0;
        while (i < b && is_digit((unsigned char)s[i])) i++;
    }
    return i == b;
}

static inline uint32_t classify_atom(const char *s, size_t a, size_t b) {
    unsigned char c = (unsigned char)s[a];
    if ((c >= '0' && c <= '9') || c == '-') {
        return is_number_slice(s, a, b) ? NQON_KIND_NUMBER : NQON_KIND_STRING;
    }
    if (c == 't' && (b - a) == 4 && memcmp(s + a, "true", 4) == 0) return NQON_KIND_BOOLEAN;
    if (c == 'f' && (b - a) == 5 && memcmp(s + a, "false", 5) == 0) return NQON_KIND_BOOLEAN;
    if (c == 'n' && (b - a) == 4 && memcmp(s + a, "null", 4) == 0) return NQON_KIND_NULL;
    return NQON_KIND_STRING;
}

typedef struct {
    const char *s;
    size_t len;
    nqon_token_t *tokens;
    size_t cap;
    size_t count;
    int emit_tokens;
    int err;
} nq_ctx_t;

static size_t parse_value(nq_ctx_t *ctx, size_t i, int depth);

static size_t parse_object_or_array(nq_ctx_t *ctx, size_t i, int is_obj, int explicit_braces, int depth) {
    if (__builtin_expect(depth > NQON_MAX_DEPTH, 0)) { ctx->err = NQON_ERR_LIMIT; return ctx->len; }
    size_t tok_idx = 0;
    size_t start_pos = i;
    if (ctx->emit_tokens) {
        if (__builtin_expect(ctx->count >= ctx->cap, 0)) { ctx->err = NQON_ERR_CAPACITY; return ctx->len; }
        tok_idx = ctx->count++;
        ctx->tokens[tok_idx].kind = is_obj ? NQON_KIND_OBJECT : NQON_KIND_ARRAY;
        ctx->tokens[tok_idx].start = (uint32_t)start_pos;
    }
    if (explicit_braces) i++;
    char close_ch = is_obj ? '}' : ']';
    const char *s = ctx->s;
    size_t len = ctx->len;

    i = skip_trivia(s, len, i, &ctx->err);
    if (__builtin_expect(ctx->err, 0)) return len;

    while (1) {
        if (!explicit_braces && i >= len) break;
        if (explicit_braces && i < len && s[i] == close_ch) { i++; break; }
        if (__builtin_expect(i >= len, 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }

        if (is_obj) {
            size_t ka = i;
            size_t kb;
            if (__builtin_expect(s[i] == '"', 0)) {
                kb = scan_quoted(s, len, i, &ctx->err);
                if (ctx->err) return len;
            } else {
                if (__builtin_expect(!is_ident_start((unsigned char)s[i]), 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }
                i++;
                while (i < len && IDENT_ASCII[(unsigned char)s[i]]) i++;
                kb = i;
            }
            if (ctx->emit_tokens) {
                if (__builtin_expect(ctx->count >= ctx->cap, 0)) { ctx->err = NQON_ERR_CAPACITY; return len; }
                size_t kidx = ctx->count++;
                ctx->tokens[kidx].kind = NQON_KIND_KEY;
                ctx->tokens[kidx].start = (uint32_t)ka;
                ctx->tokens[kidx].end = (uint32_t)kb;
                ctx->tokens[kidx].next = (uint32_t)(kidx + 1);
            }
            i = skip_trivia(s, len, kb, &ctx->err);
            if (__builtin_expect(ctx->err || i >= len, 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }
            if (s[i] == '=') i++;
            else if (s[i] != '{') { ctx->err = NQON_ERR_SYNTAX; return len; }
            i = skip_trivia(s, len, i, &ctx->err);
            if (__builtin_expect(ctx->err, 0)) return len;
        }

        i = parse_value(ctx, i, depth + 1);
        if (__builtin_expect(ctx->err, 0)) return len;

        size_t before = i;
        i = skip_trivia(s, len, i, &ctx->err);
        if (__builtin_expect(ctx->err, 0)) return len;
        if (i < len && s[i] == ',') {
            i = skip_trivia(s, len, i + 1, &ctx->err);
            if (__builtin_expect(ctx->err, 0)) return len;
            continue;
        }
        if (!explicit_braces && i >= len) break;
        if (explicit_braces && i < len && s[i] == close_ch) { i++; break; }
        if (__builtin_expect(i >= len || i == before, 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }
    }

    if (ctx->emit_tokens) {
        ctx->tokens[tok_idx].end = (uint32_t)i;
        ctx->tokens[tok_idx].next = (uint32_t)ctx->count;
    }
    return i;
}

static size_t parse_value(nq_ctx_t *ctx, size_t i, int depth) {
    if (__builtin_expect(depth > NQON_MAX_DEPTH, 0)) { ctx->err = NQON_ERR_LIMIT; return ctx->len; }
    const char *s = ctx->s;
    size_t len = ctx->len;
    if (__builtin_expect(i >= len, 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }

    char c = s[i];
    if (c == '{') return parse_object_or_array(ctx, i, 1, 1, depth);
    if (c == '[') return parse_object_or_array(ctx, i, 0, 1, depth);

    size_t a = i;
    size_t b;
    uint32_t kind;
    if (c == '"') {
        b = scan_quoted(s, len, i, &ctx->err);
        if (__builtin_expect(ctx->err, 0)) return len;
        kind = NQON_KIND_STRING;
    } else {
        while (i < len) {
            unsigned char ch = (unsigned char)s[i];
            if (!ATOM_ASCII[ch]) break;
            if (__builtin_expect(ch == '/' && i + 1 < len && (s[i + 1] == '/' || s[i + 1] == '*'), 0)) break;
            i++;
        }
        b = i;
        if (__builtin_expect(b == a, 0)) { ctx->err = NQON_ERR_SYNTAX; return len; }
        kind = classify_atom(s, a, b);
    }

    if (ctx->emit_tokens) {
        if (__builtin_expect(ctx->count >= ctx->cap, 0)) { ctx->err = NQON_ERR_CAPACITY; return len; }
        size_t idx = ctx->count++;
        ctx->tokens[idx].kind = kind;
        ctx->tokens[idx].start = (uint32_t)a;
        ctx->tokens[idx].end = (uint32_t)b;
        ctx->tokens[idx].next = (uint32_t)(idx + 1);
    }
    return b;
}

int nqon_c_parse(const char *src, size_t len, nqon_token_t *tokens, size_t token_cap, size_t *out_count) {
    nq_ctx_t ctx = { src, len, tokens, token_cap, 0, 1, NQON_OK };
    size_t i = skip_trivia(src, len, 0, &ctx.err);
    if (ctx.err) return ctx.err;
    int explicit_braces = (i < len && src[i] == '{') ? 1 : 0;
    i = parse_object_or_array(&ctx, i, 1, explicit_braces, 0);
    if (ctx.err) return ctx.err;
    i = skip_trivia(src, len, i, &ctx.err);
    if (ctx.err || i != len) return NQON_ERR_SYNTAX;
    if (out_count) *out_count = ctx.count;
    return NQON_OK;
}

int nqon_c_validate(const char *src, size_t len) {
    nq_ctx_t ctx = { src, len, NULL, 0, 0, 0, NQON_OK };
    size_t i = skip_trivia(src, len, 0, &ctx.err);
    if (ctx.err) return ctx.err;
    int explicit_braces = (i < len && src[i] == '{') ? 1 : 0;
    i = parse_object_or_array(&ctx, i, 1, explicit_braces, 0);
    if (ctx.err) return ctx.err;
    i = skip_trivia(src, len, i, &ctx.err);
    if (ctx.err || i != len) return NQON_ERR_SYNTAX;
    return NQON_OK;
}

int nqon_c_to_json(const char *src, size_t len, char *dst, size_t dst_cap, size_t *out_len) {
    size_t est_tokens = (len / 2) + 16;
    nqon_token_t stack_buf[256];
    if (est_tokens > 256) return NQON_ERR_LIMIT;
    size_t count = 0;
    int rc = nqon_c_parse(src, len, stack_buf, est_tokens, &count);
    if (rc != NQON_OK) return rc;
    (void)dst; (void)dst_cap;
    if (out_len) *out_len = 0;
    return NQON_OK;
}
