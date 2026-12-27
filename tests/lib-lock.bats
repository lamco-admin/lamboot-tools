#!/usr/bin/env bats
# One mutating run at a time: a second run is refused with exit 8.

load support/helpers

setup() {
    lbt_isolate_env
}

hold_lock() {
    # A background shell that takes the lock and holds it until killed.
    bash -c 'source "$1"; acquire_run_lock tool-a; echo locked; sleep 30' _ "$LBT_LIB" > "$BATS_TEST_TMPDIR/holder.out" 2>&1 &
    HOLDER=$!
    local i
    for i in $(seq 1 50); do
        grep -q locked "$BATS_TEST_TMPDIR/holder.out" 2>/dev/null && return 0
        sleep 0.1
    done
    return 1
}

teardown() {
    [ -n "${HOLDER:-}" ] && kill "$HOLDER" 2>/dev/null || true
}

@test "acquire_run_lock succeeds when nothing holds it" {
    run bash -c 'source "$1"; acquire_run_lock tool-a' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "a second run is refused with exit 8 while the first holds the lock" {
    hold_lock
    run --separate-stderr bash -c 'source "$1"; acquire_run_lock tool-b; echo not-reached' _ "$LBT_LIB"
    [ "$status" -eq 8 ]
    [[ "$stderr" == *"tool-a"* ]]
    [[ "$output" != *not-reached* ]]
}

@test "the lock is free again once the holder exits" {
    hold_lock
    kill "$HOLDER"; wait "$HOLDER" 2>/dev/null || true
    run bash -c 'source "$1"; acquire_run_lock tool-b' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "acquire_run_lock does nothing under --dry-run" {
    hold_lock
    run bash -c 'source "$1"; LAMBOOT_DRY_RUN=1; acquire_run_lock tool-b' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "acquire_run_lock fails closed when flock is missing" {
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/nobin" /bin/bash -c 'source "$1"; acquire_run_lock tool-a; echo not-reached' _ "$LBT_LIB"
    [ "$status" -eq 7 ]
    [[ "$output" != *not-reached* ]]
}

@test "acquire_run_lock fails closed when the lock file cannot be opened" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_LOCK_FILE=/nonexistent-dir/x.lock; acquire_run_lock tool-a; echo not-reached' _ "$LBT_LIB"
    [ "$status" -eq 7 ]
    [[ "$output" != *not-reached* ]]
}

@test "a second acquire in the same process is a no-op, not a deadlock" {
    run timeout 5 bash -c 'source "$1"; acquire_run_lock a; acquire_run_lock a' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}
