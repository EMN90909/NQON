#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Bash binding for NQON (delegates to nqon CLI / Node or Python if available)

NQON_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

nqon_validate() {
  node "$NQON_ROOT/bin/nqon.mjs" validate "$1" >/dev/null
}

nqon_to_json() {
  node "$NQON_ROOT/bin/nqon.mjs" to-json "$1"
}

nqon_get() {
  node "$NQON_ROOT/bin/nqon.mjs" get "$1" "$2"
}
