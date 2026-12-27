#!/usr/bin/env bats
# confirm_destructive: the typed answer is the only way through. No flag
# (--yes, --auto, --force, --dry-run) answers it.

load support/helpers

setup() {
    lbt_isolate_env
}

# run_confirm FLAG_ASSIGNMENT STDIN_TEXT TOKEN
run_confirm() {
    local assign="$1" input="$2" token="${3:-yes}"
    run --separate-stderr bash -c '
        source "$1"
        eval "$2"
        confirm_destructive "WIPE THE DISK" "$3"
    ' _ "$LBT_LIB" "$assign" "$token" <<<"$input"
}

@test "confirm_destructive is not answered by --yes" {
    run_confirm 'LAMBOOT_YES=1' "" yes
    [ "$status" -eq 1 ]
}

@test "confirm_destructive is not answered by --auto" {
    run_confirm 'LAMBOOT_AUTO=1; LAMBOOT_YES=1' "" yes
    [ "$status" -eq 1 ]
}

@test "confirm_destructive is not answered by --force" {
    run_confirm 'LAMBOOT_FORCE=1' "" yes
    [ "$status" -eq 1 ]
}

@test "confirm_destructive is not answered by --dry-run and says nothing ran" {
    run_confirm 'LAMBOOT_DRY_RUN=1' "yes" yes
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"DRY-RUN"* ]]
}

@test "confirm_destructive accepts the typed token even when every flag is set" {
    run_confirm 'LAMBOOT_YES=1; LAMBOOT_AUTO=1; LAMBOOT_FORCE=1' "yes" yes
    [ "$status" -eq 0 ]
}

@test "confirm_destructive accepts the typed token with no flags" {
    run_confirm ':' "yes" yes
    [ "$status" -eq 0 ]
}

@test "confirm_destructive honors a custom token and refuses the default word" {
    run_confirm ':' "remove-grub" remove-grub
    [ "$status" -eq 0 ]
    run_confirm ':' "yes" remove-grub
    [ "$status" -eq 1 ]
}

@test "confirm_destructive refuses a wrong answer and an empty stdin" {
    run_confirm ':' "y" yes
    [ "$status" -eq 1 ]
    run bash -c 'source "$1"; confirm_destructive "Q" yes' _ "$LBT_LIB" < /dev/null
    [ "$status" -eq 1 ]
}

@test "confirm_destructive writes its prompt to stderr, never stdout" {
    run_confirm ':' "yes" yes
    [ -z "$output" ]
    [[ "$stderr" == *"WIPE THE DISK"* ]]
}

@test "confirm_destructive refuses when no token is given (fail closed)" {
    run bash -c 'source "$1"; confirm_destructive "Q"' _ "$LBT_LIB" <<<"yes"
    [ "$status" -eq 1 ]
}

@test "confirm_routine keeps the old behavior: any flag answers it" {
    run bash -c 'source "$1"; LAMBOOT_YES=1; confirm_routine "Q" yes' _ "$LBT_LIB" </dev/null
    [ "$status" -eq 0 ]
}

@test "confirm (old name) still answers under --yes, --force, --auto and --dry-run" {
    local v
    for v in LAMBOOT_YES LAMBOOT_FORCE LAMBOOT_AUTO LAMBOOT_DRY_RUN; do
        run bash -c 'source "$1"; eval "$2=1"; confirm "Q" yes' _ "$LBT_LIB" "$v" </dev/null
        [ "$status" -eq 0 ]
    done
}

@test "confirm (old name) prompts on stderr, so --json stdout stays clean" {
    run --separate-stderr bash -c 'source "$1"; confirm "Q" yes' _ "$LBT_LIB" <<<"yes"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}
