#!/usr/bin/env bats
# Exit codes beyond the original eight: usage error is 1, busy is 8, the
# missing-library convention is 127, and a wrapped tool's code passes through.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "EXIT_BUSY is 8" {
    [ "$EXIT_BUSY" -eq 8 ]
}

@test "EXIT_MISSING_LIB is 127" {
    [ "$EXIT_MISSING_LIB" -eq 127 ]
}

@test "die_usage exits 1 and names the problem on stderr" {
    run --separate-stderr bash -c 'source "$1"; die_usage "bad thing"' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"bad thing"* ]]
    [ -z "$output" ]
}

@test "die_usage in JSON mode still emits one valid envelope with exit_code 1" {
    lbt_require_jq
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_JSON=1; die_usage "bad thing"' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    echo "$output" | jq -e '.exit_code == 1 and .findings[0].id == "toolkit.usage_error"' >/dev/null
}

@test "die_busy exits 8" {
    run --separate-stderr bash -c 'source "$1"; die_busy "another run is active"' _ "$LBT_LIB"
    [ "$status" -eq 8 ]
}

@test "die_with_code passes the codes 1 to 8 through unchanged" {
    local rc
    for rc in 1 2 3 4 5 6 7 8; do
        run --separate-stderr bash -c 'source "$1"; die_with_code "$2" "wrapped tool failed"' _ "$LBT_LIB" "$rc"
        [ "$status" -eq "$rc" ]
    done
}

@test "die_with_code never exits 0 and maps unknown codes to 1" {
    run --separate-stderr bash -c 'source "$1"; die_with_code 0 "x"' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    run --separate-stderr bash -c 'source "$1"; die_with_code 99 "x"' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    run --separate-stderr bash -c 'source "$1"; die_with_code abc "x"' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
}

@test "exit_code_passthrough keeps 0 to 8 and folds the rest into 1" {
    [ "$(exit_code_passthrough 0)" = "0" ]
    [ "$(exit_code_passthrough 8)" = "8" ]
    [ "$(exit_code_passthrough 9)" = "1" ]
    [ "$(exit_code_passthrough 127)" = "1" ]
    [ "$(exit_code_passthrough "")" = "1" ]
    [ "$(exit_code_passthrough "7;x")" = "1" ]
}
