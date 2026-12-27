#!/usr/bin/env bats
# The envelope "command" field is the real argv with secrets replaced by ***.
# The case table is shared with the Python tests (tools/tests/test_toolkit.py).

load support/helpers

CASES="$BATS_TEST_DIRNAME/fixtures/small/argv-redaction.json"

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "redact_argv_line gives the expected line for every case in the table" {
    lbt_require_jq
    local n i argv_json expect got failed=0
    n=$(jq length "$CASES")
    for (( i=0; i<n; i++ )); do
        mapfile -d '' -t words < <(jq -j --argjson i "$i" '.[$i].argv[] | ., "\u0000"' "$CASES")
        expect=$(jq -r --argjson i "$i" '.[$i].expect' "$CASES")
        got=$(redact_argv_line "${words[@]}")
        if [ "$got" != "$expect" ]; then
            echo "case $i ($(jq -r --argjson i "$i" '.[$i].name' "$CASES")): got [$got] want [$expect]" >&2
            failed=1
        fi
    done
    [ "$failed" -eq 0 ]
}

@test "emit_json command is the tool name and its real arguments" {
    lbt_require_jq
    run bash -c '
        lib="$1"
        set -- --json --esp "/boot/efi x"
        source "$lib"
        LAMBOOT_JSON=1
        LAMBOOT_TOOL_NAME=t
        emit_json 0' _ "$LBT_LIB"
    echo "$output" | jq -e '.command | endswith("--json --esp '"'"'/boot/efi x'"'"'")' >/dev/null
}

@test "a canary secret never reaches the envelope command field" {
    lbt_require_jq
    run bash -c '
        lib="$1"
        set -- --passphrase CANARY-SECRET-1 --alert-webhook "https://h/x?token=CANARY-TOKEN-2" --notify https://hooks.slack.com/services/T0/B0/CANARY-HOOK-3
        source "$lib"
        LAMBOOT_JSON=1
        emit_json 0' _ "$LBT_LIB"
    [[ "$output" != *CANARY* ]]
    echo "$output" | jq -e '.command | contains("--passphrase ***") and contains("token=***")' >/dev/null
}

@test "a canary secret never reaches the backup MANIFEST command" {
    run bash -c '
        lib="$1"; root="$2"
        set -- --password CANARY-SECRET-1 --alert-webhook="https://u:CANARY-PW-2@h/x"
        source "$lib"
        LAMBOOT_BACKUP_ROOT="$root"
        d=$(backup_dir_new test-tool)
        cat "$d/MANIFEST.json"' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/backups"
    [[ "$output" != *CANARY* ]]
    [[ "$output" == *'"command"'* ]]
}

@test "the envelope command stays valid JSON for an argument with quotes and a newline" {
    lbt_require_jq
    run bash -c '
        lib="$1"
        set -- --note "a \"q\" word
second"
        source "$lib"
        LAMBOOT_JSON=1
        emit_json 0' _ "$LBT_LIB"
    echo "$output" | jq -e '.command | contains("second")' >/dev/null
}

@test "lamboot_command_line (the older function) still prints what it printed" {
    run bash -c 'lib="$1"; set -- --passphrase x --json; source "$lib"; lamboot_command_line' _ "$LBT_LIB"
    [ "$output" = "_ --passphrase *** --json" ]
}
