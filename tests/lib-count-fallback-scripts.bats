#!/usr/bin/env bats
# The "0\n0" class (LAB-01): `$(... grep -c X || echo 0)` prints two zeros when
# nothing matches. tests/lib-count-fallback.bats covers the tools; this covers
# the scripts and the libraries, where the same pattern was found.

load support/helpers

PATTERN='grep -[a-zA-Z]*c[^)]*\|\| *(printf|echo)[^)]*0'

@test "no script or library counts matches with an || echo 0 fallback" {
    local f hits bad=0
    for f in "$LBT_REPO"/scripts/* "$LBT_REPO"/publish/*.sh "$LBT_REPO"/lib/*.sh; do
        [ -f "$f" ] || continue
        hits=$(grep -E "$PATTERN" "$f" | grep -vcE '^\s*#' || true)
        if [ "$hits" -gt 0 ]; then echo "$f has $hits fallback(s)" >&2; bad=1; fi
    done
    [ "$bad" -eq 0 ]
}

@test "grep -c with no match prints one 0, so '|| true' is the only fallback needed" {
    run bash -c 'n=$(printf "a\n" | grep -c zzz || true); printf "[%s]" "$n"'
    [ "$output" = "[0]" ]
}
