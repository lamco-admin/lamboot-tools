#!/bin/bash
# Runs one lib/lamboot-grub-removal.sh function as the top-level shell (the
# snapshot functions refuse to run inside a command substitution) and reports
# GR_ERROR on stderr. Usage: call.sh FUNCTION ARGS...
# GRT_FLAGS="LAMBOOT_YES=1 LAMBOOT_FORCE=1" sets toolkit flags after the library
# is loaded, the way a tool's option parser would.
set -uo pipefail
source "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"
LAMBOOT_TOOL_NAME=lamboot-migrate
LAMBOOT_TOOL_VERSION=0.10.0
source "$LAMBOOT_LIB_DIR/lamboot-esp-snapshot.sh"
source "$LAMBOOT_LIB_DIR/lamboot-grub-removal.sh"
for kv in ${GRT_FLAGS:-}; do declare -g "$kv"; done
"$@"
rc=$?
[[ -z "${GR_ERROR:-}" ]] || printf 'GR_ERROR: %s\n' "$GR_ERROR" >&2
exit "$rc"
