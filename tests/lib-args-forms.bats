#!/usr/bin/env bats
# The shared option loop: --option=value for every value flag, --json known
# before the first word is parsed, and a tool that owns --backup-dir.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    NOTE=""; PAIR=""; CALLS=0
    handler() {
        CALLS=$((CALLS + 1))
        case "$1" in
            --note) need_value "$@"; NOTE="$2"; return 2 ;;
            --pair) need_value "$@"; [[ $# -ge 3 ]] || return 0; PAIR="$2:$3"; return 3 ;;
            --dead) return 1 ;;
            --own=*) NOTE="own:${1#*=}"; return 1 ;;
            --backup-dir) need_value "$@"; NOTE="tool-backup:$2"; return 2 ;;
            --backup-dir=*) NOTE="tool-backup-eq:${1#*=}"; return 1 ;;
            *) return 0 ;;
        esac
    }
}

@test "--option=value reaches the handler as --option value" {
    lamboot_parse_args handler --note=hello
    [ "$NOTE" = "hello" ]
}

@test "the value keeps everything after the first equals sign, and may be empty" {
    lamboot_parse_args handler --note=a=b=c
    [ "$NOTE" = "a=b=c" ]
    lamboot_parse_args handler --note=
    [ -z "$NOTE" ]
}

@test "the separate-word form still works" {
    lamboot_parse_args handler --note hello
    [ "$NOTE" = "hello" ]
}

@test "a handler that reads --own=VALUE itself is called once, with the word as it came" {
    lamboot_parse_args handler --own=x
    [ "$NOTE" = "own:x" ]
    [ "$CALLS" -eq 1 ]
}

@test "a flag that takes two words, in the equals form, uses the next word too" {
    lamboot_parse_args handler --pair=one two --note=after
    [ "$PAIR" = "one:two" ]
    [ "$NOTE" = "after" ]
}

@test "a flag that takes no value refuses one, naming the flag" {
    run lamboot_parse_args handler --dead=1
    [ "$status" -eq 1 ]
    [[ "$output" == *"--dead takes no value"* ]]
}

@test "an unknown flag in the equals form is unknown, as written" {
    run lamboot_parse_args handler --zzz=1
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown option: --zzz=1"* ]]
}

@test "a common flag with a value it doesn't take is an unknown option, not a silent --quiet" {
    run lamboot_parse_args handler --quiet=1
    [ "$status" -eq 1 ]
    [[ "$output" == *"--quiet=1"* ]]
    [ "$LAMBOOT_QUIET" -eq 0 ]
}

@test "--offline=DISK and --backup-dir=DIR are common flags in the equals form" {
    lamboot_parse_args handler --offline=/x/disk.img --backup-dir=/x/bk
    [ "$LAMBOOT_OFFLINE_DISK" = "/x/disk.img" ]
    [ "$LAMBOOT_BACKUP_DIR_OPT" = "/x/bk" ]
}

@test "after a bare -- nothing is an option, in either form" {
    lamboot_parse_args handler -- --note=x --json
    [ -z "$NOTE" ]
    [ "${LAMBOOT_POSITIONAL[*]}" = "--note=x --json" ]
    [ "$LAMBOOT_JSON" -eq 0 ]
}

# ── --json known before parsing ───────────────────────────────────────────

@test "a usage error found before --json on the line is already a JSON envelope" {
    lbt_require_jq
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_TOOL_NAME=t; h() { return 0; }; lamboot_parse_args h --bogus --json' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    echo "$output" | jq -e '.exit_code == 1 and .findings[0].id == "toolkit.usage_error"' >/dev/null
}

@test "--json after a value flag is read as that flag's value, and the pre-scan still turns JSON on (a known limit of scanning by word)" {
    lbt_require_jq
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_TOOL_NAME=t; h() { case "$1" in --note) need_value "$@"; return 2 ;; esac; return 0; }; lamboot_parse_args h --note --json' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [[ "$output" == "" ]]
}

@test "lamboot_prescan_json sets --json for a tool with its own loop, and stops at a bare --" {
    lamboot_prescan_json --a --json
    [ "$LAMBOOT_JSON" -eq 1 ]
    LAMBOOT_JSON=0
    lamboot_prescan_json --a -- --json
    [ "$LAMBOOT_JSON" -eq 0 ]
}

@test "without --json a usage error is text on stderr and nothing on stdout" {
    run --separate-stderr bash -c 'source "$1"; h() { return 0; }; lamboot_parse_args h --bogus' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"unknown option: --bogus"* ]]
}

# ── a tool that owns --backup-dir ─────────────────────────────────────────

@test "by default --backup-dir is a common flag and the tool's handler never sees it" {
    lamboot_parse_args handler --backup-dir /x/bk
    [ "$LAMBOOT_BACKUP_DIR_OPT" = "/x/bk" ]
    [ -z "$NOTE" ]
    [ "$CALLS" -eq 0 ]
}

@test "with LAMBOOT_TOOL_OWNS_BACKUP_DIR=1 the word goes to the tool's handler and the library variable stays empty" {
    LAMBOOT_TOOL_OWNS_BACKUP_DIR=1
    lamboot_parse_args handler --backup-dir /x/bk
    [ "$NOTE" = "tool-backup:/x/bk" ]
    [ -z "$LAMBOOT_BACKUP_DIR_OPT" ]
}

@test "an owning tool gets --backup-dir=DIR too, from its own handler" {
    LAMBOOT_TOOL_OWNS_BACKUP_DIR=1
    lamboot_parse_args handler --backup-dir=/x/bk
    [ "$NOTE" = "tool-backup-eq:/x/bk" ]
    [ -z "$LAMBOOT_BACKUP_DIR_OPT" ]
}

@test "an owning tool whose handler doesn't know the flag gets the usual unknown-option refusal" {
    LAMBOOT_TOOL_OWNS_BACKUP_DIR=1
    h() { return 0; }
    run lamboot_parse_args h --backup-dir /x
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown option: --backup-dir"* ]]
}

@test "LAMBOOT_TOOL_OWNS_BACKUP_DIR set to anything but 1 keeps the common meaning" {
    LAMBOOT_TOOL_OWNS_BACKUP_DIR=0
    lamboot_parse_args handler --backup-dir /x/bk
    [ "$LAMBOOT_BACKUP_DIR_OPT" = "/x/bk" ]
}

@test "the option-loop comment in the library documents LAMBOOT_TOOL_OWNS_BACKUP_DIR" {
    grep -q 'LAMBOOT_TOOL_OWNS_BACKUP_DIR' "$LBT_LIB"
    awk '/^# lamboot_parse_args HANDLER/,/^lamboot_parse_args\(\)/' "$LBT_LIB" | grep -q 'LAMBOOT_TOOL_OWNS_BACKUP_DIR'
}
