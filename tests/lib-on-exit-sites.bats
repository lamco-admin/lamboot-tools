#!/usr/bin/env bats
# A tool's own `trap ... EXIT` replaces the library's cleanup (temp files,
# offline mounts, the run lock's file). The supported way is lamboot_on_exit.
# Tools that still set their own trap are in support/trap-exit-pending.txt with
# their owner; a tool that has moved must leave the list.

load support/helpers

PENDING="$BATS_TEST_DIRNAME/support/trap-exit-pending.txt"

setup() {
    lbt_isolate_env
}

@test "no tool sets its own trap on EXIT or a terminating signal (pending list)" {
    local f name hits bad=0
    for f in "$LBT_REPO"/tools/lamboot-* "$LBT_REPO"/pve/tools/lamboot-*; do
        [ -f "$f" ] || continue
        head -1 "$f" | grep -q bash || continue
        name="${f##*/}"
        hits=$(grep -E '^\s*trap [^#]*[[:space:]](EXIT|INT|TERM|HUP)([[:space:]]|$)' "$f" | grep -vcE '^\s*#' || true)
        if grep -q "^${name}[[:space:]]" "$PENDING"; then
            [ "$hits" -gt 0 ] || { echo "$name has no own trap left: remove it from trap-exit-pending.txt" >&2; bad=1; }
        else
            [ "$hits" -eq 0 ] || { echo "$name sets its own trap ($hits): use lamboot_on_exit" >&2; bad=1; }
        fi
    done
    [ "$bad" -eq 0 ]
}

@test "a tool's own trap EXIT would silence the library's cleanup (why the rule exists)" {
    run bash -c '
        source "$1"
        make_temp_file f
        printf "%s" "$LAMBOOT_SESSION_TMP" > "$2/where"
        trap "true" EXIT
        exit 0' _ "$LBT_LIB" "$BATS_TEST_TMPDIR"
    [ "$status" -eq 0 ]
    [ -d "$(cat "$BATS_TEST_TMPDIR/where")" ]
}

@test "lamboot_on_exit keeps the library's cleanup and runs the tool's function first" {
    run bash -c '
        source "$1"
        make_temp_file f
        printf "%s" "$LAMBOOT_SESSION_TMP" > "$2/where"
        mine() { echo "mine-ran"; }
        lamboot_on_exit mine
        exit 0' _ "$LBT_LIB" "$BATS_TEST_TMPDIR"
    [ "$output" = "mine-ran" ]
    [ ! -d "$(cat "$BATS_TEST_TMPDIR/where")" ]
}
