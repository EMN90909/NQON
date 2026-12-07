/* SPDX-License-Identifier: Apache-2.0 */
#include <stdio.h>
#include <string.h>
#include "../c/nqon.h"

int main(void) {
    const char *doc = "name=demo version=> private=true packages{forge=\">\"} platforms=[linux windows macos]";
    nqon_token_t toks[64];
    size_t count = 0;
    int rc = nqon_c_parse(doc, strlen(doc), toks, 64, &count);
    if (rc != 0 || count == 0) return 1;
    printf("OBJC_BINDINGS_OK\n");
    return 0;
}
