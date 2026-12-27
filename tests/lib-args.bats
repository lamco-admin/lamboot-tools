#!/usr/bin/env bats
# Value-taking options: a missing value is an error, never an endless loop.

load support/helpers

PENDING="$BATS_TEST_DIRNAME/support/trailing-flag-pending.txt"

setup() {
    lbt_isolate_env
}

@test "need_value passes when a value follows" {
    run bash -c 'source "$1"; need_value --esp /boot/efi' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "need_value fails with exit 1 when the option is last" {
    run --separate-stderr bash -c 'source "$1"; need_value --esp' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"--esp needs a value"* ]]
}

@test "need_value accepts an empty string as a value" {
    run bash -c 'source "$1"; need_value --cmdline ""' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
}

@test "need_value with no arguments fails (fail closed)" {
    run bash -c 'source "$1"; need_value' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
}

# A throwaway tool that uses the shared loop.
make_loop_tool() {
    cat > "$BATS_TEST_TMPDIR/loop-tool" <<'TOOL'
#!/bin/bash
source "$LBT_LIB"
LAMBOOT_TOOL_NAME=loop-tool
LAMBOOT_TOOL_VERSION=1.2.3
OPT_ESP=""
OPT_FLAG=0
tool_option() {
    case "$1" in
        --esp)  need_value "$@"; OPT_ESP="$2"; return 2 ;;
        --flag) OPT_FLAG=1; return 1 ;;
        --bad-consume) return 9 ;;
        --zero) return 0 ;;
    esac
    return 0
}
lamboot_parse_args tool_option "$@"
printf 'esp=%s flag=%s rest=%s\n' "$OPT_ESP" "$OPT_FLAG" "${LAMBOOT_POSITIONAL[*]:-}"
TOOL
    chmod +x "$BATS_TEST_TMPDIR/loop-tool"
}

@test "lamboot_parse_args runs tool options and common flags together" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --json --esp /x --flag --dry-run
    [ "$status" -eq 0 ]
    [ "$output" = "esp=/x flag=1 rest=" ]
}

@test "lamboot_parse_args: a trailing value flag exits 1, no spin" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --esp
    [ "$status" -eq 1 ]
}

@test "lamboot_parse_args: a handler claiming more words than exist is an error" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --bad-consume
    [ "$status" -eq 1 ]
}

@test "lamboot_parse_args: an unknown option is exit 1 naming the option" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --nope
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown option: --nope"* ]]
}

@test "lamboot_parse_args: a bare -- stops option parsing" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --flag -- --esp --json
    [ "$status" -eq 0 ]
    [ "$output" = "esp= flag=1 rest=--esp --json" ]
}

@test "lamboot_parse_args: --version prints tool and toolkit version" {
    make_loop_tool
    run --separate-stderr env LBT_LIB="$LBT_LIB" timeout 3 "$BATS_TEST_TMPDIR/loop-tool" --version
    [ "$status" -eq 0 ]
    [[ "$output" == "loop-tool 1.2.3 (lamboot-tools "* ]]
}

@test "register_subcommand with a trailing flag returns an error instead of aborting" {
    run --separate-stderr bash -c 'source "$1"; source "$2"; register_subcommand --name x --summary y --syntax' _ \
        "$LBT_LIB" "$LBT_REPO/lib/lamboot-toolkit-help.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"--syntax needs a value"* ]]
}

# Every shipped tool, given a value flag as its last argument, must exit 1
# promptly. Tools whose owners have not adopted need_value yet are listed in
# trailing-flag-pending.txt; the list entry is removed by the owner, and the
# test fails if a listed tool no longer spins (so the list cannot go stale).
check_trailing() {
    local tool="$1"; shift
    local path="$LBT_REPO/$tool"
    [ -x "$path" ] || skip "$tool not present"
    local rc=0
    LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 2 "$path" "$@" >/dev/null 2>&1 </dev/null || rc=$?
    if grep -q "^${tool##*/}[[:space:]]" "$PENDING"; then
        if [ "$rc" -ne 124 ]; then
            echo "$tool no longer spins (exit $rc): remove it from trailing-flag-pending.txt" >&2
            return 1
        fi
        skip "call site pending ($(grep "^${tool##*/}[[:space:]]" "$PENDING" | cut -f2))"
    fi
    [ "$rc" -eq 1 ]
}

@test "tool lamboot-diagnose: trailing --esp exits 1" { check_trailing tools/lamboot-diagnose --esp; }
@test "tool lamboot-doctor: trailing --risk-limit exits 1" { check_trailing tools/lamboot-doctor --risk-limit; }
@test "tool lamboot-esp: trailing --esp exits 1" { check_trailing tools/lamboot-esp check --esp; }
@test "tool lamboot-migrate: trailing --disk exits 1" { check_trailing tools/lamboot-migrate to-uefi --disk; }
@test "tool lamboot-repair: trailing --risk-limit exits 1" { check_trailing tools/lamboot-repair --risk-limit; }
@test "tool lamboot-signing-keys: trailing --output exits 1" { check_trailing tools/lamboot-signing-keys generate --output; }
@test "tool lamboot-uki-build: trailing --kernel exits 1" { check_trailing tools/lamboot-uki-build build --kernel; }
@test "tool lamboot-backup: trailing --vars-file exits 1" { check_trailing tools/lamboot-backup save --vars-file; }
@test "tool lamboot-pve-setup: trailing --role exits 1" { check_trailing pve/tools/lamboot-pve-setup setup --role; }
@test "tool lamboot-pve-fleet: trailing --vmid exits 1" { check_trailing pve/tools/lamboot-pve-fleet verify --vmid; }
@test "tool lamboot-pve-migrate: trailing --name exits 1" { check_trailing pve/tools/lamboot-pve-migrate snapshot --name; }
