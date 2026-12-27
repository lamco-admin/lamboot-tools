#!/usr/bin/env bats
# The help architecture of lamboot-backup: one registry, every surface from it.
# `--help` and `help` (the listing), `help <subcommand>` (the deep page),
# `--dump-registry`, `--version` and `lamboot-toolkit help backup <subcommand>`
# read the same entries, and every entry meets the registry contract.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    backup_require_jq
    export LAMBOOT_TOOLKIT_TOOL_PATH="$BK_REPO/tools"
    TOOLKIT="$BK_REPO/tools/lamboot-toolkit"
    REG="$BATS_TEST_TMPDIR/registry.json"
    "$BK_TOOL" --dump-registry > "$REG" < /dev/null
    NAMES=$(jq -r '.subcommands[].name' "$REG")
}

@test "--help, -h and help print one listing that names every subcommand and exits 0" {
    run "$BK_TOOL" --help < /dev/null; [ "$status" -eq 0 ]; a="$output"
    run "$BK_TOOL" -h < /dev/null;     [ "$status" -eq 0 ]; [ "$output" = "$a" ]
    run "$BK_TOOL" help < /dev/null;   [ "$status" -eq 0 ]; [ "$output" = "$a" ]
    for n in $NAMES; do [[ "$a" == *"  $n "* ]]; done
    [[ "$a" == *"Exit codes:"* ]]
}

@test "help <subcommand> exists for every subcommand and agrees with the dump" {
    for n in $NAMES; do
        run "$BK_TOOL" help "$n" < /dev/null
        [ "$status" -eq 0 ] || { echo "help $n exits $status"; return 1; }
        page="$output"
        [[ "$page" == "lamboot-backup $n"* ]]
        for section in "SYNTAX:" "EXAMPLES:" "NOTES:" "OFFLINE:" "PRIVILEGE:" "DOCUMENTATION:"; do
            [[ "$page" == *"$section"* ]] || { echo "help $n lacks $section"; return 1; }
        done
        [[ "$page" == *"$(jq -r --arg n "$n" '.subcommands[] | select(.name == $n) | .syntax' "$REG")"* ]]
        [[ "$page" == *"$(jq -r --arg n "$n" '.subcommands[] | select(.name == $n) | .summary' "$REG")"* ]]
        while IFS= read -r ex; do [[ "$page" == *"$ex"* ]] || { echo "help $n lacks the example $ex"; return 1; }; done \
            < <(jq -r --arg n "$n" '.subcommands[] | select(.name == $n) | .examples[]' "$REG")
    done
}

@test "help of an unknown subcommand exits 1 and says where to look" {
    run --separate-stderr "$BK_TOOL" help frobnicate < /dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown subcommand: frobnicate"* ]]
}

@test "every registry entry has a summary, syntax, an example, markers, a valid maturity and real see-also names" {
    jq -e '[.subcommands[] | select((.summary == "") or (.syntax == "") or ((.examples | length) == 0)
        or (.maturity | IN("stable","beta","experimental") | not)
        or (.offline_capable | type != "boolean") or (.requires_root | type != "boolean"))] | length == 0' "$REG"
    names=$(jq -r '.subcommands[].name' "$REG")
    while IFS= read -r ref; do
        [[ "$names" == *"$ref"* ]] || { echo "see-also names $ref, which isn't a subcommand"; return 1; }
    done < <(jq -r '.subcommands[].see_also[]' "$REG")
}

@test "every example in the registry parses with the tool's own argument parser" {
    while IFS=$'\t' read -r n ex; do
        words=($ex)
        [ "${words[0]}" = sudo ] && words=("${words[@]:1}")
        [ "${words[0]}" = lamboot-backup ] || { echo "example doesn't start with the tool: $ex"; return 1; }
        run bash -c 'source "$1"; shift; parse_args "$@"; printf "%s" "$OPT_SUBCOMMAND"' _ "$BK_TOOL" "${words[@]:1}"
        [ "$status" -eq 0 ] && [ "$output" = "$n" ] || { echo "does not parse ($status, $output): $ex"; return 1; }
    done < <(jq -r '.subcommands[] | .name as $n | .examples[] | [$n, .] | @tsv' "$REG")
}

@test "the documented unattended forms are among the examples" {
    jq -e '[.subcommands[] | select(.name == "restore") | .examples[] | select(contains("--yes"))] | length >= 1' "$REG"
    jq -e '[.subcommands[] | select(.name == "restore") | .examples[] | select(contains("--force"))] | length >= 1' "$REG"
    jq -e '[.subcommands[] | select(.name == "delete") | .examples[] | select(contains("--yes"))] | length >= 1' "$REG"
}

@test "--version prints the tool version and the toolkit version" {
    toolkit=$(awk -F'"' '/^readonly LAMBOOT_TOOLKIT_VERSION=/ { print $2 }' "$BK_REPO/lib/lamboot-toolkit-lib.sh")
    run "$BK_TOOL" --version < /dev/null
    [ "$status" -eq 0 ]
    [[ "$output" =~ ^lamboot-backup\ [0-9]+\.[0-9]+\.[0-9]+\ \(lamboot-tools\ $toolkit\)$ ]]
}

@test "the dispatcher reaches every subcommand page, delete and verify included" {
    for n in $NAMES; do
        run "$TOOLKIT" help backup "$n" < /dev/null
        [ "$status" -eq 0 ] || { echo "lamboot-toolkit help backup $n exits $status"; return 1; }
        [[ "$output" == "lamboot-backup $n"* ]]
    done
}

@test "no registry text has a dash in its prose" {
    # The page layout's own words ("Yes: Supports --offline DISK") come from
    # lib/lamboot-toolkit-help.sh, which this tool doesn't own.
    ! grep -q $'\xe2\x80\x94\|\xe2\x80\x93' "$REG"
}

@test "a subcommand's own --help shows its page" {
    for n in $NAMES; do
        run "$BK_TOOL" "$n" --help < /dev/null; [ "$status" -eq 0 ]; page="$output"
        run "$BK_TOOL" help "$n" < /dev/null; [ "$output" = "$page" ]
    done
}

@test "the list help says live media shows the copies on the converted disk" {
    run "$BK_TOOL" help list < /dev/null
    [[ "$output" == *"live media"* && "$output" == *"copies"* ]] || { echo "$output" >&2; return 1; }
}
