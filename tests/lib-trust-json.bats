#!/usr/bin/env bats
# The loader block every tool starts with: when it refuses to load the library
# from a directory others can write and --json is on the line, it prints a
# document on stdout, not silence.

load support/helpers

setup() {
    lbt_isolate_env
    BAD="$BATS_TEST_TMPDIR/badlib"
    mkdir -p "$BAD"
    chmod 0777 "$BAD"
    TOOL="$BATS_TEST_TMPDIR/tool"
    {
        printf '#!/bin/bash\n'
        cat "$BATS_TEST_DIRNAME/support/lib-dir-preamble.sh"
        printf '_lamboot_lib_dir="${LAMBOOT_LIB_DIR:-/usr/lib/lamboot-tools}"\n'
        printf 'lamboot_require_trusted_lib_dir "$_lamboot_lib_dir" "$@" || exit 7\n'
        printf 'echo loaded\n'
    } > "$TOOL"
    chmod 0755 "$TOOL"
}

@test "with --json the refusal is one valid envelope on stdout with exit code 7" {
    lbt_require_jq
    LAMBOOT_LIB_DIR="$BAD" run --separate-stderr "$TOOL" check --json
    [ "$status" -eq 7 ]
    echo "$output" | jq -e '.exit_code == 7 and .tool == "tool" and .findings[0].id == "toolkit.library_untrusted" and .summary.findings_by_severity.error == 1' >/dev/null
    [[ "$stderr" == *"refusing to load the library"* ]]
}

@test "the envelope passes the schema" {
    lbt_require_jq
    LAMBOOT_LIB_DIR="$BAD" "$TOOL" --json > "$BATS_TEST_TMPDIR/env.json" 2>/dev/null || true
    run python3 "$BATS_TEST_DIRNAME/support/jsonschema_lite.py" "$LBT_REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
}

@test "the run id has the shape the backup store checks, and the timestamp is UTC" {
    lbt_require_jq
    LAMBOOT_LIB_DIR="$BAD" "$TOOL" --json > "$BATS_TEST_TMPDIR/env.json" 2>/dev/null || true
    jq -e '.run_id | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$")' "$BATS_TEST_TMPDIR/env.json" >/dev/null
    jq -e '.timestamp | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")' "$BATS_TEST_TMPDIR/env.json" >/dev/null
}

@test "a directory name with a quote, a backslash and a newline can't break the document" {
    lbt_require_jq
    local odd="$BATS_TEST_TMPDIR/we\"ird\\"$'\n'"dir"
    mkdir -p "$odd"; chmod 0777 "$odd"
    LAMBOOT_LIB_DIR="$odd" "$TOOL" --json > "$BATS_TEST_TMPDIR/env.json" 2>/dev/null || true
    jq -e '.findings[0].message | contains("we\"ird")' "$BATS_TEST_TMPDIR/env.json" >/dev/null
}

@test "without --json the refusal is text on stderr and stdout stays empty" {
    LAMBOOT_LIB_DIR="$BAD" run --separate-stderr "$TOOL" check
    [ "$status" -eq 7 ]
    [ -z "$output" ]
    [[ "$stderr" == *"refusing to load the library"* ]]
}

@test "--json after a bare -- is a word, not the option" {
    LAMBOOT_LIB_DIR="$BAD" run --separate-stderr "$TOOL" -- --json
    [ "$status" -eq 7 ]
    [ -z "$output" ]
}

@test "a tool that passes no arguments to the block keeps the old behavior" {
    local old="$BATS_TEST_TMPDIR/oldtool"
    {
        printf '#!/bin/bash\n'
        cat "$BATS_TEST_DIRNAME/support/lib-dir-preamble.sh"
        printf 'lamboot_require_trusted_lib_dir "${LAMBOOT_LIB_DIR}" || exit 7\n'
    } > "$old"
    chmod 0755 "$old"
    LAMBOOT_LIB_DIR="$BAD" run --separate-stderr "$old" --json
    [ "$status" -eq 7 ]
    [ -z "$output" ]
}

@test "a trusted directory loads and prints nothing extra" {
    local good="$BATS_TEST_TMPDIR/goodlib"
    mkdir -m 0755 "$good"
    LAMBOOT_LIB_DIR="$good" run "$TOOL" --json
    [ "$status" -eq 0 ]
    [ "$output" = "loaded" ]
}
