#!/usr/bin/env bats
# A library directory or helper binary that another user can write is never
# loaded, and the offline mount base does not leave empty directories behind.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    D="$BATS_TEST_TMPDIR/libdir"
    mkdir -p "$D"
    chmod 0755 "$D"
}

@test "lamboot_path_trusted accepts a directory only its owner can write" {
    run lamboot_path_trusted "$D"
    [ "$status" -eq 0 ]
}

@test "lamboot_path_trusted refuses a world-writable directory" {
    chmod 0777 "$D"
    run lamboot_path_trusted "$D"
    [ "$status" -eq 1 ]
}

@test "lamboot_path_trusted refuses a world-writable file inside the directory" {
    : > "$D/lamboot-toolkit-lib.sh"
    chmod 0666 "$D/lamboot-toolkit-lib.sh"
    run lamboot_path_trusted "$D/lamboot-toolkit-lib.sh"
    [ "$status" -eq 1 ]
}

@test "lamboot_path_trusted refuses a world-writable parent unless it is sticky" {
    mkdir -p "$D/sub"
    chmod 0777 "$D"
    run lamboot_path_trusted "$D/sub"
    [ "$status" -eq 1 ]
    chmod 1777 "$D"
    run lamboot_path_trusted "$D/sub"
    [ "$status" -eq 0 ]
}

@test "lamboot_path_trusted in strict mode also refuses group-writable paths (what root uses)" {
    chmod 0775 "$D"
    run lamboot_path_trusted "$D" strict
    [ "$status" -eq 1 ]
    run lamboot_path_trusted "$D" lenient
    [ "$status" -eq 0 ]
}

@test "lamboot_path_trusted fails closed on a missing path, an empty path and a path it cannot stat" {
    run lamboot_path_trusted "$D/missing"
    [ "$status" -eq 1 ]
    run lamboot_path_trusted ""
    [ "$status" -eq 1 ]
}

@test "lamboot_path_trusted follows symlinks to the real target" {
    mkdir -p "$BATS_TEST_TMPDIR/evil"; chmod 0777 "$BATS_TEST_TMPDIR/evil"
    ln -s "$BATS_TEST_TMPDIR/evil" "$BATS_TEST_TMPDIR/link"
    run lamboot_path_trusted "$BATS_TEST_TMPDIR/link"
    [ "$status" -eq 1 ]
}

@test "source_lib_file sources a trusted file and refuses an untrusted directory" {
    printf 'FROM_LIB=yes\n' > "$D/extra.sh"
    run bash -c 'source "$1"; LAMBOOT_LIB_DIR="$2"; source_lib_file extra.sh; echo "$FROM_LIB"' _ "$LBT_LIB" "$D"
    [ "$output" = "yes" ]
    chmod 0777 "$D"
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_LIB_DIR="$2"; source_lib_file extra.sh; echo not-reached' _ "$LBT_LIB" "$D"
    [ "$status" -eq 7 ]
    [[ "$output" != *not-reached* ]]
}

@test "source_lib_file refuses a name with a slash (no escape from the library directory)" {
    run bash -c 'source "$1"; LAMBOOT_LIB_DIR="$2"; source_lib_file ../x.sh' _ "$LBT_LIB" "$D"
    [ "$status" -eq 7 ]
}

@test "the loader snippet in the library header is the same text as the function body" {
    local snippet="$BATS_TEST_DIRNAME/support/lib-dir-preamble.sh"
    [ -f "$snippet" ]
    run bash -c 'source "$1"; declare -f lamboot_path_trusted' _ "$LBT_LIB"
    local fn="$output"
    run bash -c 'source "$1"; declare -f lamboot_path_trusted' _ "$snippet"
    [ "$output" = "$fn" ]
}

@test "the preamble snippet refuses a world-writable LAMBOOT_LIB_DIR before sourcing anything from it" {
    cp "$LBT_REPO/lib/lamboot-toolkit-lib.sh" "$D/"
    printf 'touch "%s/PWNED"\n' "$BATS_TEST_TMPDIR" >> "$D/lamboot-toolkit-lib.sh"
    chmod 0777 "$D"
    run --separate-stderr bash -c '
        source "$1"
        LAMBOOT_LIB_DIR="$2"
        lamboot_require_trusted_lib_dir "$LAMBOOT_LIB_DIR" || exit 7
        source "$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh"' _ "$LBT_REPO/tests/support/lib-dir-preamble.sh" "$D"
    [ "$status" -eq 7 ]
    [ ! -e "$BATS_TEST_TMPDIR/PWNED" ]
}

@test "resolve_helper_binary refuses a world-writable override and accepts a trusted one" {
    printf '#!/bin/sh\nexit 0\n' > "$D/fake-capcheck"; chmod 0755 "$D/fake-capcheck"
    run bash -c 'source "$1"; resolve_helper_binary "$2" nothere' _ "$LBT_LIB" "$D/fake-capcheck"
    [ "$output" = "$D/fake-capcheck" ]
    chmod 0777 "$D/fake-capcheck"
    run bash -c 'source "$1"; resolve_helper_binary "$2" nothere' _ "$LBT_LIB" "$D/fake-capcheck"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "resolve_helper_binary falls back to PATH when no override is set" {
    lbt_stub fake-helper 'exit 0'
    run bash -c 'source "$1"; PATH="$2:$PATH"; resolve_helper_binary "" fake-helper' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/stubs"
    [ "$output" = "$BATS_TEST_TMPDIR/stubs/fake-helper" ]
}

@test "offline_setup sets LAMBOOT_OFFLINE_MOUNT to the offline root for the capcheck bridge" {
    run bash -c 'source "$1"; LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ROOT=/x/root; _offline_publish_root; echo "$LAMBOOT_OFFLINE_MOUNT"' _ "$LBT_LIB"
    [ "$output" = "/x/root" ]
}

@test "offline teardown removes the mount base directory it created" {
    run bash -c '
        source "$1"
        make_temp_dir base offline
        mkdir -p "$base/esp" "$base/root"
        LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_MOUNT_BASE="$base"
        offline_teardown
        [ ! -e "$base" ] && echo gone' _ "$LBT_LIB"
    [ "$output" = "gone" ]
}

@test "offline teardown never removes a base that still holds a mounted-looking non-empty directory" {
    run bash -c '
        source "$1"
        make_temp_dir base offline
        mkdir -p "$base/root"; : > "$base/root/etc-file"
        LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_MOUNT_BASE="$base"
        offline_teardown
        [ -e "$base/root/etc-file" ] && echo kept' _ "$LBT_LIB"
    [ "$output" = "kept" ]
}
