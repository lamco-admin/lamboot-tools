#!/usr/bin/env bats
# The directories and lookups a tool's tests need to redirect, honored only for
# a user who isn't root: lamboot_state_dir and lamboot_find_tool.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    S="$BATS_TEST_TMPDIR/scratch"
    mkdir -p "$S"
}

# ── lamboot_state_dir ─────────────────────────────────────────────────────

@test "lamboot_state_dir is /var/lib/NAME with no override" {
    [ "$(lamboot_state_dir lamboot-doctor)" = "/var/lib/lamboot-doctor" ]
}

@test "a non-root run takes LAMBOOT_STATE_DIR when it is set" {
    LAMBOOT_STATE_DIR="$S/state"
    [ "$(lamboot_state_dir lamboot-doctor)" = "$S/state" ]
}

@test "a root run ignores LAMBOOT_STATE_DIR, so an inherited variable can't redirect it" {
    LAMBOOT_STATE_DIR="$S/state"
    _lamboot_is_root() { return 0; }
    [ "$(lamboot_state_dir lamboot-doctor)" = "/var/lib/lamboot-doctor" ]
}

@test "the override must be an absolute path without a newline, or it is ignored" {
    LAMBOOT_STATE_DIR="relative/state"
    [ "$(lamboot_state_dir x)" = "/var/lib/x" ]
    LAMBOOT_STATE_DIR=$'/a\nb'
    [ "$(lamboot_state_dir x)" = "/var/lib/x" ]
    LAMBOOT_STATE_DIR=""
    [ "$(lamboot_state_dir x)" = "/var/lib/x" ]
}

@test "a name that isn't a plain word is refused with exit 1" {
    local n
    for n in "" "../x" "a/b" ".hidden"; do
        run lamboot_state_dir "$n"
        [ "$status" -eq 1 ] || { echo "accepted [$n]" >&2; return 1; }
    done
}

# ── lamboot_find_tool ─────────────────────────────────────────────────────

mk_tool() { # mk_tool DIR NAME
    mkdir -p "$1"
    printf '#!/bin/sh\nexit 0\n' > "$1/$2"
    chmod 0755 "$1/$2"
}

@test "lamboot_find_tool finds a tool on PATH" {
    mk_tool "$S/bin" lamboot-fake
    PATH="$S/bin:$PATH"
    [ "$(lamboot_find_tool lamboot-fake)" = "$S/bin/lamboot-fake" ]
}

@test "LAMBOOT_TOOLKIT_TOOL_PATH replaces PATH completely, so a test sees no tool the machine has" {
    mk_tool "$S/real" lamboot-fake
    mk_tool "$S/stubs" lamboot-other
    PATH="$S/real:$PATH"
    LAMBOOT_TOOLKIT_TOOL_PATH="$S/stubs"
    run lamboot_find_tool lamboot-fake
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(lamboot_find_tool lamboot-other)" = "$S/stubs/lamboot-other" ]
}

@test "an empty LAMBOOT_TOOLKIT_TOOL_PATH finds nothing at all" {
    mk_tool "$S/real" lamboot-fake
    PATH="$S/real:$PATH"
    LAMBOOT_TOOLKIT_TOOL_PATH=""
    run lamboot_find_tool lamboot-fake
    [ "$status" -eq 1 ]
}

@test "a root run ignores LAMBOOT_TOOLKIT_TOOL_PATH" {
    mk_tool "$S/real" lamboot-fake
    PATH="$S/real:$PATH"
    LAMBOOT_TOOLKIT_TOOL_PATH="$S/stubs"
    _lamboot_is_root() { return 0; }
    [ "$(lamboot_find_tool lamboot-fake)" = "$S/real/lamboot-fake" ]
}

@test "a tool beside the caller is found when PATH doesn't have it, and LAMBOOT_TOOLKIT_NO_SIBLINGS turns that off" {
    mk_tool "$S/tree" lamboot-sib
    printf '#!/bin/bash\nsource "$1"\nlamboot_find_tool lamboot-sib\n' > "$S/tree/caller"
    chmod 0755 "$S/tree/caller"
    run "$S/tree/caller" "$LBT_LIB"
    [ "$output" = "$S/tree/lamboot-sib" ]
    LAMBOOT_TOOLKIT_NO_SIBLINGS=1 run "$S/tree/caller" "$LBT_LIB"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "a file that isn't executable is not a tool" {
    mkdir -p "$S/stubs"
    printf 'x' > "$S/stubs/lamboot-plain"
    LAMBOOT_TOOLKIT_TOOL_PATH="$S/stubs"
    run lamboot_find_tool lamboot-plain
    [ "$status" -eq 1 ]
}

@test "a name with a slash is refused, so the lookup can't leave its directories" {
    mk_tool "$S/stubs" lamboot-x
    LAMBOOT_TOOLKIT_TOOL_PATH="$S/stubs"
    run lamboot_find_tool "../stubs/lamboot-x"
    [ "$status" -eq 1 ]
}

# ── lamboot_etc_path ──────────────────────────────────────────────────────

@test "lamboot_etc_path is the path itself with no override" {
    [ "$(lamboot_etc_path /etc/fstab)" = "/etc/fstab" ]
}

@test "a non-root run with LAMBOOT_ETC_ROOT keeps the path under that tree" {
    LAMBOOT_ETC_ROOT="$S/tree"
    [ "$(lamboot_etc_path /etc/fstab)" = "$S/tree/etc/fstab" ]
    [ "$(lamboot_etc_path /boot/efi/loader/loader.conf)" = "$S/tree/boot/efi/loader/loader.conf" ]
}

@test "a root run ignores LAMBOOT_ETC_ROOT, so an inherited variable can't redirect what a real run writes" {
    LAMBOOT_ETC_ROOT="$S/tree"
    _lamboot_is_root() { return 0; }
    [ "$(lamboot_etc_path /etc/fstab)" = "/etc/fstab" ]
}

@test "lamboot_etc_path refuses a relative path or one with .. in it" {
    LAMBOOT_ETC_ROOT="$S/tree"
    local p
    for p in "" "etc/fstab" "/etc/../../x"; do
        run lamboot_etc_path "$p"
        [ "$status" -eq 1 ] || { echo "accepted [$p]" >&2; return 1; }
        [ -z "$output" ]
    done
}

@test "an override that isn't an absolute path is ignored" {
    LAMBOOT_ETC_ROOT="relative"
    [ "$(lamboot_etc_path /etc/fstab)" = "/etc/fstab" ]
}
