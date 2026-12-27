#!/usr/bin/env bats
# Static check for the "0\n0" bug class: `$(... | grep -c X || printf 0)` prints
# two zeros when nothing matches, and the value then breaks JSON and arithmetic.
# Use count_matches or as_int from the library. Tools whose owners have not
# converted yet are in count-fallback-pending.txt (remove the line when done;
# the test fails if a listed tool is already clean).

load support/helpers

PENDING="$BATS_TEST_DIRNAME/support/count-fallback-pending.txt"
PATTERN='grep -c[^)]*\|\| *(printf|echo)[^)]*0'

@test "no tool uses grep -c with an || printf 0 fallback" {
    local f name hits failures=""
    for f in "$LBT_REPO"/tools/lamboot-* "$LBT_REPO"/pve/tools/lamboot-*; do
        [ -f "$f" ] || continue
        head -1 "$f" | grep -q bash || continue
        name=$(basename "$f")
        hits=$(grep -cE "$PATTERN" "$f" || true)
        if grep -q "^$name[[:space:]]" "$PENDING"; then
            [ "$hits" -gt 0 ] || failures+="$name is clean: remove it from count-fallback-pending.txt"$'\n'
        else
            [ "$hits" -eq 0 ] || failures+="$name has $hits grep -c || printf 0 fallback(s)"$'\n'
        fi
    done
    [ -z "$failures" ] || { printf '%s' "$failures" >&2; return 1; }
}

@test "the library itself has no such fallback outside its documentation comment" {
    run bash -c 'grep -nE "$1" "$2" | grep -v "^[0-9]*:#"' _ "$PATTERN" "$LBT_LIB"
    [ "$status" -eq 1 ]
}
