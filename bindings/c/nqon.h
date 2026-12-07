/* SPDX-License-Identifier: Apache-2.0 */
#ifndef NQON_H
#define NQON_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    NQON_KIND_OBJECT  = 1,
    NQON_KIND_ARRAY   = 2,
    NQON_KIND_STRING  = 3,
    NQON_KIND_NUMBER  = 4,
    NQON_KIND_BOOLEAN = 5,
    NQON_KIND_NULL    = 6,
    NQON_KIND_KEY     = 7
} nqon_kind_t;

typedef struct {
    uint32_t kind;   /* nqon_kind_t */
    uint32_t next;   /* preorder index of next sibling / subtree end */
    uint32_t start;  /* byte offset in source buffer */
    uint32_t end;    /* exclusive byte offset in source buffer */
} nqon_token_t;

typedef enum {
    NQON_OK = 0,
    NQON_ERR_SYNTAX = -1,
    NQON_ERR_CAPACITY = -2,
    NQON_ERR_LIMIT = -3,
    NQON_ERR_DUPLICATE = -4
} nqon_status_t;

/* Zero-copy parse of an NQON document into a flat preorder token tape. */
int nqon_c_parse(const char *src, size_t len, nqon_token_t *tokens, size_t token_cap, size_t *out_count);

/* Zero-allocation validation of an NQON document. */
int nqon_c_validate(const char *src, size_t len);

/* Convert NQON document to compact JSON. */
int nqon_c_to_json(const char *src, size_t len, char *dst, size_t dst_cap, size_t *out_len);

#ifdef __cplusplus
}
#endif

#endif /* NQON_H */
