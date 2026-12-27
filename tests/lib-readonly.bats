#!/usr/bin/env bats
# A tool that changes nothing says so when asked to force, confirm or automate.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "by default --force, --yes and --auto are accepted silently" {
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --force; parse_common_flag --yes; parse_common_flag --auto' _ "$LBT_LIB"
    [ -z "$stderr" ]
}

@test "a read-only tool warns that --force, --yes, -y and --auto have no effect" {
    local f
    for f in --force --yes -y --auto; do
        run --separate-stderr bash -c 'source "$1"; LAMBOOT_TOOL_NAME=lamboot-diagnose; lamboot_declare_readonly; parse_common_flag "$2"' _ "$LBT_LIB" "$f"
        [[ "$stderr" == *"lamboot-diagnose makes no changes: $f has no effect"* ]] || { echo "no warning for $f: $stderr" >&2; return 1; }
    done
}

@test "a read-only tool does not warn about --dry-run, which is true of any tool" {
    run --separate-stderr bash -c 'source "$1"; lamboot_declare_readonly; parse_common_flag --dry-run' _ "$LBT_LIB"
    [ -z "$stderr" ]
}

@test "the flag is still consumed and its state set, so no tool's behavior changes" {
    run bash -c 'source "$1"; lamboot_declare_readonly; parse_common_flag --force 2>/dev/null; echo "rc=$? force=$LAMBOOT_FORCE"' _ "$LBT_LIB"
    [ "$output" = "rc=1 force=1" ]
}

@test "--quiet hides the warning" {
    run --separate-stderr bash -c 'source "$1"; lamboot_declare_readonly; LAMBOOT_QUIET=1; parse_common_flag --yes' _ "$LBT_LIB"
    [ -z "$stderr" ]
}

@test "the warning goes through terminal_safe (a hostile tool name can't send escapes)" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_TOOL_NAME=$'"'"'t\e[2J'"'"'; lamboot_declare_readonly; parse_common_flag --force' _ "$LBT_LIB"
    [[ "$stderr" != *$'\e'* ]]
}
