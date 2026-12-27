#!/usr/bin/env bats
# lamboot-toolkit dispatcher smoke tests — help, version, subcommand parsing.

setup() {
    TOOLKIT="$BATS_TEST_DIRNAME/../tools/lamboot-toolkit"
    LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    [ -x "$TOOLKIT" ] || skip "dispatcher not executable"
    export LAMBOOT_LIB_DIR="$LIB_DIR"
}

@test "dispatcher prints help without args" {
    run "$TOOLKIT" help
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-toolkit"* ]]
}

@test "dispatcher --help works" {
    run "$TOOLKIT" --help
    [ "$status" -eq 0 ]
}

@test "dispatcher version works" {
    run "$TOOLKIT" version
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-toolkit"* ]]
}

@test "dispatcher --version works" {
    run "$TOOLKIT" --version
    [ "$status" -eq 0 ]
}

@test "dispatcher status runs" {
    run "$TOOLKIT" status
    [ "$status" -eq 0 ]
    [[ "$output" == *"Core tools"* ]]
}

@test "dispatcher verify runs" {
    run "$TOOLKIT" verify
    # 2 when a core tool of the suite isn't installed here (it was 0 before verify counted that).
    [ "$status" -eq 0 ] || [ "$status" -eq 1 ] || [ "$status" -eq 2 ]
    [[ "$output" == *"shared library"* ]]
}

@test "dispatcher rejects unknown subcommand" {
    run "$TOOLKIT" thisisnotacommand
    [ "$status" -ne 0 ]
}

@test "dispatcher run with no tool name fails" {
    run "$TOOLKIT" run
    [ "$status" -ne 0 ]
}

@test "sec: a tool whose library can't be loaded says so and exits 127" {
    for t in lamboot-diagnose lamboot-toolkit lamboot-esp lamboot-migrate; do
        local rc=0 out
        out=$(LAMBOOT_LIB_DIR=/nonexistent timeout 10 "${BATS_TEST_DIRNAME}/../tools/$t" --version 2>&1) || rc=$?
        [ "$rc" -eq 127 ]
        [[ "$out" == *"can't load lamboot-toolkit-lib.sh"* ]]
    done
}
