#!/usr/bin/env bats
# checksums_match, the check of a SHA256SUMS list. The sha256sum of uutils
# (Ubuntu 26.04) can't read back a line whose file name is escaped, and a backup
# that held such a file was called damaged there. The stub acts like it, so the
# fault shows on every distribution.

bats_require_minimum_version 1.5.0
load support/helpers

setup() {
    lbt_isolate_env
    D="$BATS_TEST_TMPDIR/d"
    mkdir -p "$D/sub"
    REAL=$(command -v sha256sum)
    lbt_stub sha256sum '
        case " $* " in *" --check "*|*" -c "*)
            for list; do :; done
            case "$list" in -*) list=/dev/stdin ;; esac
            all=$(cat "$list")
            if grep -q "^\\\\" <<< "$all"; then exit 1; fi
            exec "'"$REAL"'" "$@" <<< "$all" ;;
        esac
        exec "'"$REAL"'" "$@"'
    lbt_load_lib
    printf 'a\n' > "$D/plain"
    printf 'c\n' > "$D/sub/x y"
}

listed() { ( cd "$D" && "$REAL" -- "$@" > SHA256SUMS ); }

@test "the stub refuses an escaped line, as uutils does" {
    printf 'b\n' > "$D/odd\\name"
    listed 'odd\name'
    run bash -c 'cd "$1" && sha256sum --check SHA256SUMS' _ "$D"
    [ "$status" -ne 0 ]
}

@test "a list of plain names matches, and a changed file doesn't" {
    listed plain 'sub/x y'
    checksums_match "$D"
    printf 'z\n' > "$D/sub/x y"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
}

@test "names with a backslash and a newline match beside plain ones" {
    printf 'b\n' > "$D/odd\\name"
    printf 'n\n' > "$D/two"$'\n'"lines"
    listed plain 'odd\name' "two"$'\n'"lines" 'sub/x y'
    checksums_match "$D"
}

@test "a list of escaped names only matches" {
    printf 'b\n' > "$D/dev-disk\\x2duuid"
    listed 'dev-disk\x2duuid'
    checksums_match "$D"
}

@test "a changed or missing file with an escaped name doesn't match" {
    printf 'b\n' > "$D/odd\\name"
    listed plain 'odd\name'
    printf 'B\n' > "$D/odd\\name"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
    rm "$D/odd\\name"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
}

@test "a changed plain file beside an escaped name doesn't match" {
    printf 'b\n' > "$D/odd\\name"
    listed plain 'odd\name'
    printf 'A\n' > "$D/plain"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
}

@test "a damaged line, an empty list and a missing list don't match" {
    printf 'b\n' > "$D/odd\\name"
    listed 'odd\name'
    printf '\\0123  odd\\\\name\n' >> "$D/SHA256SUMS"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
    : > "$D/SHA256SUMS"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
    rm "$D/SHA256SUMS"
    run checksums_match "$D"
    [ "$status" -ne 0 ]
}

@test "another list is checked by its name" {
    ( cd "$D" && "$REAL" plain > ARCHIVE.SHA256SUMS )
    checksums_match "$D" ARCHIVE.SHA256SUMS
}
