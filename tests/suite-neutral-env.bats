#!/usr/bin/env bats
# The suite's neutral environment (tests/support/suite.bash): a test can't lean
# on the developer's account, locale, umask or installed copy of the tools.

load support/helpers

@test "HOME and the XDG directories are the suite's own" {
    local v
    for v in HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_RUNTIME_DIR; do
        [[ "${!v}" == "$LBT_SUITE_DIR"/* ]] || { echo "$v=${!v}"; return 1; }
        [ -d "${!v}" ]
    done
    [ "$(stat -c %a "$XDG_RUNTIME_DIR")" = 700 ]
}

@test "the locale, the time zone and the umask are fixed" {
    [ "$LC_ALL" = C.UTF-8 ]
    [ "$TZ" = UTC ]
    [ "$(umask)" = 0022 ]
}

@test "nothing the suite starts writes a core file" {
    [ "$(ulimit -c)" = 0 ]
    [ "$(bash -c 'ulimit -c')" = 0 ]
    [ "$(ulimit -H -c)" = 0 ]
}

@test "the library is the checkout's" {
    [ "$LAMBOOT_LIB_DIR" -ef "$LBT_REPO/lib" ]
}

@test "no lamboot program of an installed copy is reachable" {
    local d found
    local -a dirs
    IFS=: read -r -a dirs <<< "$PATH"
    for d in "${dirs[@]}"; do
        for found in "$d"/lamboot-*; do
            [ ! -x "$found" ] || [[ "$found" == "$LBT_REPO"/* ]] || { echo "reachable: $found"; return 1; }
        done
    done
}

@test "a suite started on a machine with installed tools hides them and keeps their neighbors" {
    local mini="$BATS_TEST_TMPDIR/mini" inst="$BATS_TEST_TMPDIR/installed"
    mkdir -p "$mini/tests/support" "$inst"
    cp "$LBT_REPO/tests/setup_suite.bash" "$mini/tests/"
    cp "$LBT_REPO/tests/support/suite.bash" "$LBT_REPO/tests/support/power-fence.bash" \
        "$LBT_REPO/tests/support/sleep-shim.sh" "$mini/tests/support/"
    printf '#!/bin/sh\nexit 0\n' > "$inst/lamboot-toolkit"
    printf '#!/bin/sh\nexit 0\n' > "$inst/neighbor-program"
    chmod +x "$inst/lamboot-toolkit" "$inst/neighbor-program"
    # @TEST and not @test: older bats (1.10, Ubuntu 24.04) counts a test line
    # inside a here-document as a test of this file, and never runs it.
    sed 's/^@TEST/@test/' > "$mini/tests/x.bats" <<'EOF'
@TEST "inner" {
    ! command -v lamboot-toolkit
    command -v neighbor-program
    [ "$HOME" != /nonexistent-home ]
    [ "$LAMBOOT_LIB_DIR" != /nonexistent-lib ]
    [ "$(umask)" = 0022 ]
}
EOF
    umask 077
    run env PATH="$inst:$PATH" LAMBOOT_LIB_DIR=/nonexistent-lib LANG=de_DE.UTF-8 bats "$mini/tests/x.bats"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "no suite file has a test line inside a here-document" {
    local f
    for f in "$LBT_REPO"/tests/*.bats "$LBT_REPO"/pve/tests/*.bats; do
        awk -v f="${f##*/}" '
            end != "" { s = $0; sub(/^\t+/, "", s); if (s == end) end = ""; else if (/^[[:space:]]*@test /) { print f ":" NR ": " $0; bad = 1 }; next }
            { line = $0; gsub(/<<</, "", line) }
            match(line, /<<-?[[:space:]]*[\047"\\]?[A-Z][A-Z_]*/) {
                w = substr(line, RSTART, RLENGTH); gsub(/[^A-Z_]/, "", w); end = w
            }
            END { exit bad }' "$f" || return 1
    done
}
