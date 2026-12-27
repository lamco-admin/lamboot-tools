#!/usr/bin/env bats
# A question a script can't answer ends by itself, and the one call site that
# lets --auto answer says so by name.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    LIB="$REPO/lib/lamboot-toolkit-lib.sh"
}

# ask FLAGS CALL: the call with the flags set, stdin as the caller gives it.
ask() { bash -c 'source "$1"; for kv in $2; do declare -g "$kv"; done; eval "$3"' _ "$LIB" "$1" "$2"; }

@test "a pipe nobody closes ends as a declined question, not a hang" {
    mkfifo "$BATS_TEST_TMPDIR/held"
    exec 7<>"$BATS_TEST_TMPDIR/held"
    run timeout 20 bash -c 'source "$1"; LAMBOOT_CONFIRM_TIMEOUT=1; confirm_destructive "Delete it" delete <&7' _ "$LIB"
    exec 7>&-
    [ "$status" -eq 1 ]
}

@test "the typed word on a pipe still answers, with or without a newline-closed input" {
    run bash -c 'source "$1"; printf "delete\n" | confirm_destructive "Delete it" delete' _ "$LIB"
    [ "$status" -eq 0 ]
    run ask "" 'confirm_destructive "Delete it" delete < /dev/null'
    [ "$status" -eq 1 ]
}

@test "a timeout setting that isn't a positive number falls back to the default wait" {
    run bash -c 'source "$1"; LAMBOOT_CONFIRM_TIMEOUT=never; printf "delete\n" | confirm_destructive "Delete it" delete' _ "$LIB"
    [ "$status" -eq 0 ]
}

@test "--yes and --dry-run never reach the read" {
    for call in 'confirm_explicit "Q" w' 'confirm_routine "Q" w'; do
        run ask "LAMBOOT_YES=1" "read() { echo READ-REACHED; return 1; }; $call"
        [ "$status" -eq 0 ]
        [[ "$output" != *READ-REACHED* ]]
    done
    for call in 'confirm_explicit "Q" w' 'confirm_destructive "Q" w' 'confirm_explicit_or_auto "Q" w'; do
        run ask "LAMBOOT_DRY_RUN=1" "read() { echo READ-REACHED; return 1; }; $call"
        [ "$status" -eq 2 ]
        [[ "$output" != *READ-REACHED* ]]
    done
}

@test "--auto alone doesn't answer confirm_explicit" {
    run ask "LAMBOOT_AUTO=1 LAMBOOT_YES=1" 'confirm_explicit "Unmount" unmount < /dev/null'
    [ "$status" -eq 1 ]
}

@test "confirm_explicit_or_auto is answered by --auto, by --yes and by the word, and says which flag" {
    run ask "LAMBOOT_AUTO=1 LAMBOOT_YES=1" 'confirm_explicit_or_auto "Unmount" unmount < /dev/null'
    [ "$status" -eq 0 ]
    [[ "$output" == *"confirmation given by --auto"* ]]
    run ask "LAMBOOT_YES=1" 'confirm_explicit_or_auto "Unmount" unmount < /dev/null'
    [ "$status" -eq 0 ]
    [[ "$output" == *"confirmation given by --yes"* ]]
    run ask "LAMBOOT_FORCE=1" 'confirm_explicit_or_auto "Unmount" unmount < /dev/null'
    [ "$status" -eq 1 ]
}
