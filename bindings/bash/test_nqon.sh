#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/nqon.sh"
nqon_validate "$NQON_ROOT/examples/project-latest.nqon"
test "$(nqon_get "$NQON_ROOT/examples/project-latest.nqon" version)" = ">"
test "$(nqon_get "$NQON_ROOT/examples/project-latest.nqon" packages.forge)" = ">"
test "$(nqon_get "$NQON_ROOT/examples/project-latest.nqon" platforms[1])" = "windows"
echo "BASH_BINDINGS_OK"
