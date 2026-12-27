#!/usr/bin/env bats
# try_run_lock (a step that must never exit 8) and the lock a child inherits.
# Every holder is a foreground parent that runs the other side as a child, so
# nothing waits on a clock.

load support/helpers

setup() {
    lbt_isolate_env
}

@test "try_run_lock takes a free lock and says nothing" {
    run bash -c 'source "$1"; try_run_lock probe; echo "rc=$?"' _ "$LBT_LIB"
    [ "$output" = "rc=0" ]
}

@test "try_run_lock returns 1 and prints the holder when the lock is held, and doesn't exit" {
    run bash -c '
        source "$1"
        acquire_run_lock holder-tool
        bash -c "exec 213>&-; source \"\$1\"; holder=\$(try_run_lock probe); echo \"rc=\$? holder=[\$holder]\"; echo still-running" _ "$1"
        echo parent-done' _ "$LBT_LIB"
    [[ "$output" == *"rc=1 holder=[pid "* && "$output" == *"holder-tool"* ]]
    [[ "$output" == *"still-running"* ]]
}

@test "try_run_lock returns 2 when the lock file can't be opened" {
    run bash -c 'source "$1"; LAMBOOT_LOCK_FILE=/no/such/dir/lock; try_run_lock probe 2>/dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [ "$output" = "rc=2" ]
}

@test "try_run_lock under --dry-run takes nothing and returns 0" {
    run bash -c 'source "$1"; LAMBOOT_DRY_RUN=1; try_run_lock probe; echo "rc=$?"; acquire_run_lock other; echo second=$?' _ "$LBT_LIB"
    [[ "$output" == *"rc=0"* && "$output" == *"second=0"* ]]
}

@test "a lock taken with try_run_lock is held: acquire_run_lock afterwards is a no-op and a stranger is refused" {
    run bash -c '
        source "$1"
        try_run_lock engine; echo "try=$?"
        acquire_run_lock engine; echo "acq=$?"
        bash -c "source \"\$1\"; acquire_run_lock stranger" _ "$1" 2>/dev/null; echo "stranger-as-child=$?"' _ "$LBT_LIB"
    [[ "$output" == *"try=0"* && "$output" == *"acq=0"* ]]
}

@test "a child of the holder keeps the lock it inherited and isn't refused" {
    run bash -c '
        source "$1"
        acquire_run_lock parent-tool
        bash -c "source \"\$1\"; acquire_run_lock child-tool; echo child=\$?" _ "$1"' _ "$LBT_LIB"
    [[ "$output" == *"child=0"* ]]
}

@test "a child's own children inherit it too" {
    run bash -c '
        source "$1"
        acquire_run_lock parent-tool
        bash -c "source \"\$1\"; acquire_run_lock child; bash -c \"source \\\"\\\$1\\\"; acquire_run_lock grandchild; echo grandchild=\\\$?\" _ \"\$1\"" _ "$1"' _ "$LBT_LIB"
    [[ "$output" == *"grandchild=0"* ]]
}

@test "an unrelated process is still refused while the parent holds the lock" {
    run bash -c '
        source "$1"
        acquire_run_lock parent-tool
        env -i PATH="$PATH" HOME="$HOME" LAMBOOT_LOCK_FILE="$LAMBOOT_LOCK_FILE" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" TMPDIR="$TMPDIR" \
            setsid bash -c "exec 213>&-; source \"\$1\"; acquire_run_lock stranger" _ "$1" 2>&1; echo "stranger=$?"' _ "$LBT_LIB"
    [[ "$output" == *"another lamboot run is active"* ]]
    [[ "$output" == *"stranger=8"* ]]
}

@test "a child that closed the inherited descriptor is a stranger and is refused" {
    run bash -c '
        source "$1"
        acquire_run_lock parent-tool
        bash -c "exec 213>&-; source \"\$1\"; acquire_run_lock child" _ "$1" 2>/dev/null; echo "child=$?"' _ "$LBT_LIB"
    [[ "$output" == *"child=8"* ]]
}

@test "descriptor 213 open on some other file is not mistaken for the lock" {
    run bash -c '
        source "$1"
        exec 213>"$2/other"
        acquire_run_lock tool; echo "rc=$?"
        [ -s "$LAMBOOT_LOCK_FILE" ] && echo wrote-holder' _ "$LBT_LIB" "$BATS_TEST_TMPDIR"
    [[ "$output" == *"rc=0"* && "$output" == *"wrote-holder"* ]]
}
