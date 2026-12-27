#!/usr/bin/env bats
# The "Global flags" block of every tool's help says what parse_common_flag
# accepts, and says what the confirmations really do.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    LIB="$REPO/lib"
}

listing() {
    bash -c 'source "$1/lamboot-toolkit-lib.sh"; source "$1/lamboot-toolkit-help.sh"; LAMBOOT_TOOL_NAME=demo; print_full_listing' _ "$LIB" \
        | awk '/^Global flags/ { on = 1; next } /^Exit codes/ { on = 0 } on'
}

# The labels of parse_common_flag's case, one flag per line. Machinery flags
# (--dump-registry, --) are not for a user's help.
accepted() {
    awk '/^parse_common_flag\(\) \{/ { on = 1 } on && /^\}/ { exit } on && /^        -[^)]*\)/ { sub(/\).*/, ""); gsub(/[ \t]/, ""); n = split($0, a, "|"); for (i = 1; i <= n; i++) print a[i] }' \
        "$LIB/lamboot-toolkit-lib.sh" | grep -vE '^(--|--dump-registry.*)$' | LC_ALL=C sort -u
}

listed() { listing | grep -oE '(^|[ ,])--?[a-z][a-z-]*' | tr -d ' ,' | LC_ALL=C sort -u; }

@test "the help lists every flag parse_common_flag accepts, and no other" {
    [ -n "$(accepted)" ]
    diff <(accepted) <(listed)
}

@test "--yes answers the named operation, --auto doesn't, and --force skips no safety check" {
    run listing
    [[ "$output" == *"--yes, -y"*"Answer the confirmation of the operation you named"* ]]
    [[ "$output" == *"--auto"*"doesn't answer that confirmation"* ]]
    [[ "$output" != *"Skip safety checks"* ]]
    [[ "$output" != *"implies --yes"* ]]
}

@test "the exit line names every exit code the library defines" {
    run bash -c 'source "$1/lamboot-toolkit-lib.sh"; source "$1/lamboot-toolkit-help.sh"; LAMBOOT_TOOL_NAME=demo; print_full_listing' _ "$LIB"
    codes=$(grep -E '^readonly EXIT_[A-Z_]+=' "$LIB/lamboot-toolkit-lib.sh" | cut -d= -f2)
    for c in $codes; do
        printf '%s\n' "$output" | awk '/^Exit codes/ { on = 1; next } on' | grep -qE "(^|  )$c [a-z_]+" || { echo "exit $c missing"; false; }
    done
}

@test "the man page's global flags are the help's, and neither listing carries a dash" {
    page="$BATS_TEST_TMPDIR/man"
    mkdir -p "$page"
    LAMBOOT_LIB_DIR="$LIB" "$REPO/scripts/registry-to-man" "$REPO/tools/lamboot-esp" "$page"
    man_flags=$(awk '/^\.SH GLOBAL FLAGS/ { on = 1; next } /^\.SH EXIT/ { on = 0 } on && /^\.B / { sub(/^\.B /, ""); gsub(/\\-/, "-"); print }' "$page/lamboot-esp.1")
    help_flags=$(listing | grep '^  -' | cut -c3-24 | sed 's/[[:space:]]*$//')
    [ -n "$man_flags" ]
    diff <(printf '%s\n' "$man_flags") <(printf '%s\n' "$help_flags")
    ! grep -qE 'implies|Skip safety checks|Answer yes to interactive' "$page/lamboot-esp.1"
    run bash "$REPO/tools/lamboot-esp" help check
    [[ "$output" != *$'\xe2\x80\x94'* ]]
    run bash "$REPO/tools/lamboot-esp" help
    [[ "$output" != *$'\xe2\x80\x94'* ]]
}
