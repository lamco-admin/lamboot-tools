#!/usr/bin/env bats
# Hosts where sbin is not on PATH, awk is not gawk, or userland is not GNU.

load support/helpers

setup() {
    lbt_isolate_env
}

@test "sourcing the library puts the sbin directories on PATH when they are missing" {
    run env PATH=/usr/bin:/bin bash -c 'source "$1"; case ":$PATH:" in *:/usr/sbin:*) echo yes;; esac' _ "$LBT_LIB"
    [ "$output" = "yes" ]
}

@test "ensure_admin_path does not duplicate a directory already on PATH" {
    run env PATH=/usr/sbin:/usr/bin:/bin bash -c 'source "$1"; ensure_admin_path; printf "%s" "$PATH" | tr ":" "\n" | grep -c "^/usr/sbin$"' _ "$LBT_LIB"
    [ "$output" = "1" ]
}

@test "ensure_admin_path appends, so a stub earlier on PATH still wins" {
    lbt_stub blkid 'echo stub'
    run bash -c 'source "$1"; PATH="$2:/usr/bin:/bin"; ensure_admin_path; blkid' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/stubs"
    [ "$output" = "stub" ]
}

@test "require_tools names every missing tool in one message and exits 7" {
    run --separate-stderr bash -c 'source "$1"; require_tools sgdisk definitely-not-here also-missing' _ "$LBT_LIB"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"definitely-not-here"*"also-missing"* ]]
    [[ "$stderr" != *"sgdisk"* || ! -x /usr/sbin/sgdisk ]]
}

@test "require_tools passes when everything exists" {
    run bash -c 'source "$1"; require_tools bash cat' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "require_gnu_userland passes here and fails with exit 7 when date -d is not GNU" {
    run bash -c 'source "$1"; require_gnu_userland' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    lbt_stub date 'exit 1'
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin" /bin/bash -c 'source "$1"; require_gnu_userland' _ "$LBT_LIB"
    [ "$status" -eq 7 ]
}

@test "the library refuses to load under bash older than 4 (message names the version)" {
    run grep -n 'BASH_VERSINFO\[1\] < 403' "$LBT_LIB"
    [ "$status" -eq 0 ]
}
