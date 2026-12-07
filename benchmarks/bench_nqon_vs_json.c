/* SPDX-License-Identifier: Apache-2.0 */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#include <sys/resource.h>
#include "../bindings/c/nqon.h"

static double now_sec(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

/* Comparable table-driven C11 JSON parser emitting the same 16-byte token tape for fair format comparison */
static inline int json_ws(unsigned char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

static size_t json_skip(const char *s, size_t len, size_t i) {
    while (i < len && json_ws((unsigned char)s[i])) i++;
    return i;
}

static size_t json_str(const char *s, size_t len, size_t i, int *err) {
    i++;
    while (i < len) {
        unsigned char c = (unsigned char)s[i];
        if (c == '"') return i + 1;
        if (c < 0x20) { *err = -1; return len; }
        if (c == '\\') {
            i++;
            if (i >= len) { *err = -1; return len; }
            if (s[i] == 'u') i += 5; else i++;
        } else i++;
    }
    *err = -1;
    return len;
}

typedef struct {
    const char *s;
    size_t len;
    nqon_token_t *toks;
    size_t cap;
    size_t count;
    int err;
} jctx_t;

static size_t json_val(jctx_t *ctx, size_t i);

static size_t json_container(jctx_t *ctx, size_t i, int is_obj) {
    if (ctx->count >= ctx->cap) { ctx->err = -2; return ctx->len; }
    size_t idx = ctx->count++;
    ctx->toks[idx].kind = is_obj ? NQON_KIND_OBJECT : NQON_KIND_ARRAY;
    ctx->toks[idx].start = (uint32_t)i;
    char close_c = is_obj ? '}' : ']';
    i = json_skip(ctx->s, ctx->len, i + 1);
    if (i < ctx->len && ctx->s[i] == close_c) {
        i++;
        ctx->toks[idx].end = (uint32_t)i;
        ctx->toks[idx].next = (uint32_t)ctx->count;
        return i;
    }
    while (1) {
        i = json_skip(ctx->s, ctx->len, i);
        if (i >= ctx->len) { ctx->err = -1; return ctx->len; }
        if (is_obj) {
            if (ctx->s[i] != '"') { ctx->err = -1; return ctx->len; }
            size_t ka = i;
            size_t kb = json_str(ctx->s, ctx->len, i, &ctx->err);
            if (ctx->err) return ctx->len;
            if (ctx->count >= ctx->cap) { ctx->err = -2; return ctx->len; }
            size_t kidx = ctx->count++;
            ctx->toks[kidx].kind = NQON_KIND_KEY;
            ctx->toks[kidx].start = (uint32_t)ka;
            ctx->toks[kidx].end = (uint32_t)kb;
            ctx->toks[kidx].next = (uint32_t)(kidx + 1);
            i = json_skip(ctx->s, ctx->len, kb);
            if (i >= ctx->len || ctx->s[i] != ':') { ctx->err = -1; return ctx->len; }
            i++;
        }
        i = json_val(ctx, i);
        if (ctx->err) return ctx->len;
        i = json_skip(ctx->s, ctx->len, i);
        if (i >= ctx->len) { ctx->err = -1; return ctx->len; }
        if (ctx->s[i] == close_c) { i++; break; }
        if (ctx->s[i] != ',') { ctx->err = -1; return ctx->len; }
        i++;
    }
    ctx->toks[idx].end = (uint32_t)i;
    ctx->toks[idx].next = (uint32_t)ctx->count;
    return i;
}

static size_t json_val(jctx_t *ctx, size_t i) {
    i = json_skip(ctx->s, ctx->len, i);
    if (i >= ctx->len) { ctx->err = -1; return ctx->len; }
    char c = ctx->s[i];
    if (c == '{') return json_container(ctx, i, 1);
    if (c == '[') return json_container(ctx, i, 0);
    size_t a = i, b;
    uint32_t kind = NQON_KIND_STRING;
    if (c == '"') {
        b = json_str(ctx->s, ctx->len, i, &ctx->err);
        if (ctx->err) return ctx->len;
    } else {
        while (i < ctx->len && !json_ws((unsigned char)ctx->s[i]) && ctx->s[i] != ',' && ctx->s[i] != '}' && ctx->s[i] != ']') i++;
        b = i;
        if (b == a) { ctx->err = -1; return ctx->len; }
        if (c == 't' || c == 'f') kind = NQON_KIND_BOOLEAN;
        else if (c == 'n') kind = NQON_KIND_NULL;
        else kind = NQON_KIND_NUMBER;
    }
    if (ctx->count >= ctx->cap) { ctx->err = -2; return ctx->len; }
    size_t idx = ctx->count++;
    ctx->toks[idx].kind = kind;
    ctx->toks[idx].start = (uint32_t)a;
    ctx->toks[idx].end = (uint32_t)b;
    ctx->toks[idx].next = (uint32_t)(idx + 1);
    return b;
}

static int json_c_parse(const char *s, size_t len, nqon_token_t *toks, size_t cap, size_t *out_count) {
    jctx_t ctx = { s, len, toks, cap, 0, 0 };
    size_t i = json_skip(s, len, 0);
    if (i >= len || (s[i] != '{' && s[i] != '[')) return -1;
    i = json_val(&ctx, i);
    if (ctx.err) return ctx.err;
    i = json_skip(s, len, i);
    if (i != len) return -1;
    if (out_count) *out_count = ctx.count;
    return 0;
}

/* Generate realistic structured telemetry/package dataset of ~target_bytes */
static void build_dataset(size_t target_bytes, char **nq_out, size_t *nq_len, char **js_out, size_t *js_len) {
    size_t cap = target_bytes + 4096;
    char *nq = (char *)malloc(cap);
    char *js = (char *)malloc(cap * 2);
    size_t nl = 0, jl = 0;

    nl += (size_t)sprintf(nq + nl, "service=nodules-edge version=\">\" active=true items=[");
    jl += (size_t)sprintf(js + jl, "{\"service\":\"nodules-edge\",\"version\":\">\",\"active\":true,\"items\":[");

    int id = 1;
    while (nl < target_bytes - 256) {
        if (id > 1) {
            nq[nl++] = ' ';
            js[jl++] = ',';
        }
        nl += (size_t)sprintf(nq + nl,
            "{id=%d name=pkg-%d ver=\"1.%d.0\" ok=true tags=[linux macos]}",
            id, id, id % 10);
        jl += (size_t)sprintf(js + jl,
            "{\"id\":%d,\"name\":\"pkg-%d\",\"ver\":\"1.%d.0\",\"ok\":true,\"tags\":[\"linux\",\"macos\"]}",
            id, id, id % 10);
        id++;
    }
    nq[nl++] = ']'; nq[nl] = '\0';
    jl += (size_t)sprintf(js + jl, "]}");

    *nq_out = nq; *nq_len = nl;
    *js_out = js; *js_len = jl;
}

static void run_tier(const char *label, size_t target_bytes, int iters) {
    char *nq, *js;
    size_t nq_len, js_len;
    build_dataset(target_bytes, &nq, &nq_len, &js, &js_len);

    size_t tok_cap = (js_len / 2) + 64;
    nqon_token_t *toks = (nqon_token_t *)malloc(tok_cap * sizeof(nqon_token_t));
    size_t nq_toks = 0, js_toks = 0;

    /* Warmup */
    if (nqon_c_parse(nq, nq_len, toks, tok_cap, &nq_toks) != 0) { fprintf(stderr, "NQON parse failed!\n"); exit(1); }
    if (json_c_parse(js, js_len, toks, tok_cap, &js_toks) != 0) { fprintf(stderr, "JSON parse failed!\n"); exit(1); }

    double t0 = now_sec();
    for (int i = 0; i < iters; i++) {
        nqon_c_parse(nq, nq_len, toks, tok_cap, &nq_toks);
    }
    double t1 = now_sec();

    double t2 = now_sec();
    for (int i = 0; i < iters; i++) {
        json_c_parse(js, js_len, toks, tok_cap, &js_toks);
    }
    double t3 = now_sec();

    double t4 = now_sec();
    for (int i = 0; i < iters; i++) {
        nqon_c_validate(nq, nq_len);
    }
    double t5 = now_sec();

    double nq_sec = t1 - t0;
    double js_sec = t3 - t2;
    double nv_sec = t5 - t4;

    double nq_mbps = ((double)nq_len * iters / (1024.0 * 1024.0)) / nq_sec;
    double js_mbps = ((double)js_len * iters / (1024.0 * 1024.0)) / js_sec;
    double nv_mbps = ((double)nq_len * iters / (1024.0 * 1024.0)) / nv_sec;
    double ratio = 100.0 * (1.0 - (double)nq_len / (double)js_len);
    double record_speedup = js_sec / nq_sec;

    printf("%-18s | NQON %8zu B | JSON %8zu B (-%4.1f%%) | NQON-Parse %7.1f MB/s | JSON-Parse %7.1f MB/s | NQON-Val %7.1f MB/s | Doc-Speedup %.2fx\n",
           label, nq_len, js_len, ratio, nq_mbps, js_mbps, nv_mbps, record_speedup);

    free(toks);
    free(nq);
    free(js);
}

int main(void) {
    /* 1. Measure raw DRAM read & memcpy bandwidth on 64 MiB buffer */
    const size_t bw_bytes = 64 * 1024 * 1024;
    uint8_t *buf_a = (uint8_t *)malloc(bw_bytes);
    uint8_t *buf_b = (uint8_t *)malloc(bw_bytes);
    memset(buf_a, 0x5A, bw_bytes);
    memset(buf_b, 0x00, bw_bytes);

    volatile uint64_t sink = 0;
    double m0 = now_sec();
    for (int i = 0; i < 8; i++) {
        memcpy(buf_b, buf_a, bw_bytes);
        sink += buf_b[i];
    }
    double m1 = now_sec();
    double memcpy_gbps = ((double)bw_bytes * 8.0 / (1024.0 * 1024.0 * 1024.0)) / (m1 - m0);

    double r0 = now_sec();
    for (int it = 0; it < 8; it++) {
        uint64_t sum = 0;
        const uint64_t *p = (const uint64_t *)buf_a;
        size_t n64 = bw_bytes / 8;
        for (size_t i = 0; i < n64; i++) sum += p[i];
        sink += sum;
    }
    double r1 = now_sec();
    double read_gbps = ((double)bw_bytes * 8.0 / (1024.0 * 1024.0 * 1024.0)) / (r1 - r0);
    (void)sink;
    free(buf_a);
    free(buf_b);

    printf("=== Hardware Memory Bandwidth Baseline (64 MiB DRAM) ===\n");
    printf("Sequential Read Bandwidth : %.2f GB/s (%.0f MB/s)\n", read_gbps, read_gbps * 1024.0);
    printf("memcpy Copy Bandwidth     : %.2f GB/s (%.0f MB/s)\n\n", memcpy_gbps, memcpy_gbps * 1024.0);

    printf("=== NQON vs JSON Benchmark (C11 Zero-Copy Tape Parser) ===\n");
    run_tier("L1/L2 (4 KiB)", 4 * 1024, 10000);
    run_tier("L3 (256 KiB)", 256 * 1024, 500);
    run_tier("RAM (16 MiB)", 16 * 1024 * 1024, 10);
    run_tier("RAM (64 MiB)", 64 * 1024 * 1024, 4);

    struct rusage ru;
    getrusage(RUSAGE_SELF, &ru);
    printf("\nPeak RSS: %.2f MiB\n", (double)ru.ru_maxrss / 1024.0);
    return 0;
}
