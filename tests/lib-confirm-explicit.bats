#!/usr/bin/env bats
# confirm_explicit QUESTION TOKEN: the confirmation for the operation the user
# named on the command line (to-uefi on a named disk, esp clean --apply). Only
# --yes answers it. --auto and --force never do, and --dry-run asks nothing.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
}

# Run confirm_explicit in a fresh shell with the given command-line flags parsed
# by the library's own flag parser and STDIN fed from $1.
ask() { # ask STDIN FLAG...
    local input="$1"; shift
    run --separate-stderr bash -c '
        source "$1"; shift
        for f in "$@"; do parse_common_flag "$f" || true; done
        confirm_explicit "Convert /dev/sda" to-uefi
        echo "rc=$?"' _ "$LBT_LIB" "$@" <<< "$input"
}

@test "--yes alone answers it, says so on stderr, and reads nothing" {
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --yes; confirm_explicit "Convert /dev/sda" to-uefi < /dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=0" ]]
    [[ "$stderr" == *"confirmation given by --yes"* ]]
    [[ "$stderr" == *"Convert /dev/sda"* ]]
}

@test "-y is --yes" {
    ask "" -y
    [[ "$output" == "rc=0" ]]
}

@test "--auto alone does not answer it: it prompts, and with no input declines" {
    ask "" --auto
    [[ "$output" == "rc=1" ]]
    [[ "$stderr" == *"type to-uefi"* ]]
}

@test "--force alone does not answer it" {
    ask "" --force
    [[ "$output" == "rc=1" ]]
}

@test "--auto and --yes together answer it" {
    ask "" --auto --yes
    [[ "$output" == "rc=0" ]]
    ask "" --yes --auto
    [[ "$output" == "rc=0" ]]
}

@test "--yes with --force answers it, --force adds nothing" {
    ask "" --force --yes
    [[ "$output" == "rc=0" ]]
}

@test "a tool that sets LAMBOOT_YES itself (no --auto) is answered too" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_YES=1; confirm_explicit "q" w < /dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=0" ]]
}

@test "LAMBOOT_YES from --auto with LAMBOOT_AUTO set is not an answer" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_YES=1; LAMBOOT_AUTO=1; confirm_explicit "q" w < /dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
}

@test "the exact word typed on stdin passes" {
    run --separate-stderr bash -c 'source "$1"; confirm_explicit "q" to-uefi <<< "to-uefi"; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=0" ]]
}

@test "another word, a padded word, end of input and an empty token decline" {
    local reply
    for reply in "yes" "To-uefi" " to-uefi" "to-uefi "; do
        run --separate-stderr bash -c 'source "$1"; confirm_explicit "q" to-uefi <<< "$2"; echo "rc=$?"' _ "$LBT_LIB" "$reply"
        [[ "$output" == "rc=1" ]] || { echo "accepted [$reply]" >&2; return 1; }
    done
    run --separate-stderr bash -c 'source "$1"; confirm_explicit "q" to-uefi < /dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
    run --separate-stderr bash -c 'source "$1"; confirm_explicit "q" "" <<< ""; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
}

@test "under --dry-run it asks nothing, reads nothing and returns 2, even with --yes" {
    run --separate-stderr bash -c '
        source "$1"; parse_common_flag --dry-run; parse_common_flag --yes
        printf "to-uefi\n" > "$2"
        confirm_explicit "Convert /dev/sda" to-uefi < "$2"; echo "rc=$?"
        [ "$(cat "$2")" = "to-uefi" ] && echo input-untouched' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/in"
    [[ "$output" == *"rc=2"* ]]
    [[ "$stderr" == *"DRY-RUN: would ask: Convert /dev/sda"* ]]
}

@test "stdout stays clean for --json: the prompt and the --yes line go to stderr" {
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --json; parse_common_flag --yes; confirm_explicit "q" w < /dev/null' _ "$LBT_LIB"
    [ -z "$output" ]
    run --separate-stderr bash -c 'source "$1"; confirm_explicit "q" w < /dev/null' _ "$LBT_LIB"
    [ -z "$output" ]
}

@test "hostile question text can't drive the terminal, in the prompt and in the --yes line" {
    local q=$'bad \033[31mred\a\rtext'
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --yes; confirm_explicit "$2" w < /dev/null' _ "$LBT_LIB" "$q"
    [[ "$stderr" != *$'\033'* && "$stderr" != *$'\a'* && "$stderr" != *$'\r'* ]]
    run --separate-stderr bash -c 'source "$1"; confirm_explicit "$2" w <<< "no"' _ "$LBT_LIB" "$q"
    [[ "$stderr" != *$'\033'* && "$stderr" != *$'\a'* ]]
}

@test "--yes with --quiet still logs that --yes gave the confirmation" {
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --quiet; parse_common_flag --yes; confirm_explicit "q" w < /dev/null' _ "$LBT_LIB"
    [[ "$stderr" == *"confirmation given by --yes"* ]]
}

@test "confirm_destructive is unchanged: --yes, --auto and --force still don't answer it" {
    run --separate-stderr bash -c 'source "$1"; parse_common_flag --yes; parse_common_flag --auto; parse_common_flag --force; confirm_destructive "q" w < /dev/null; echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
}

@test "confirm_routine is unchanged: --auto, --force and --dry-run still answer it" {
    local f
    for f in --auto --force --dry-run --yes; do
        run --separate-stderr bash -c 'source "$1"; parse_common_flag "$2"; confirm_routine "q" < /dev/null; echo "rc=$?"' _ "$LBT_LIB" "$f"
        [[ "$output" == "rc=0" ]] || { echo "$f didn't answer" >&2; return 1; }
    done
}

@test "the three levels are described together above the functions" {
    awk '/^# Three levels of confirmation/,/^confirm_routine\(\)/' "$LBT_LIB" | grep -q 'confirm_explicit'
    awk '/^# Three levels of confirmation/,/^confirm_routine\(\)/' "$LBT_LIB" | grep -q 'keeps working'
}
