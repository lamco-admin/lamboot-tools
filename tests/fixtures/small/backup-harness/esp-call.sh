#!/bin/bash
# Runs one lib/lamboot-esp-snapshot.sh function as the top-level shell (the
# library refuses make_temp_dir inside a command substitution, which is where
# bats' run would put it) and prints the result globals on a last line.
# Usage: esp-call.sh FUNCTION ARGS...
source "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"
source "$LAMBOOT_LIB_DIR/lamboot-esp-snapshot.sh"
"$@"
rc=$?
printf 'RESULT files=%s bytes=%s unchanged=%s restored=[%s] extra=[%s]\n' "$ESP_SNAPSHOT_FILES" "$ESP_SNAPSHOT_BYTES" \
    "$ESP_SNAPSHOT_UNCHANGED" "${ESP_SNAPSHOT_RESTORED[*]-}" "${ESP_SNAPSHOT_EXTRA[*]-}"
exit "$rc"
