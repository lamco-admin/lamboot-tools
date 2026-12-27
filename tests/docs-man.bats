#!/usr/bin/env bats
# The man pages are generated from the help registries (make man). A
# committed page must equal a fresh generation, apart from the two lines that
# carry today's date. The two hand-written pages are checked for their header
# version and for rendering.

load support/docs-files

normalize() {
    python3 -c 'import re,sys; t=sys.stdin.read(); t=re.sub(r"^\.\\\" Generated: .*\n", "", t, flags=re.M); t=re.sub(r"^(\.TH \"[^\"]+\" \"[0-9]\" )\"[0-9-]+\"", r"\1\"DATE\"", t, flags=re.M); sys.stdout.write(t)'
}

@test "each registry-generated man page equals a fresh generation" {
    local t src out failed=0
    for t in backup diagnose doctor esp migrate repair signing-keys toolkit uki-build nvram; do
        src="$DOCS_REPO/tools/lamboot-$t"
        out="$BATS_TEST_TMPDIR/gen-$t"
        mkdir -p "$out"
        LAMBOOT_LIB_DIR="$DOCS_REPO/lib" "$DOCS_REPO/scripts/registry-to-man" "$src" "$out" >/dev/null
        if ! diff <(normalize < "$DOCS_REPO/man/lamboot-$t.1") <(normalize < "$out/lamboot-$t.1") >/dev/null; then
            echo "man/lamboot-$t.1 differs from a fresh generation: run make man"
            failed=1
        fi
    done
    for t in pve-setup pve-fleet pve-migrate; do
        out="$BATS_TEST_TMPDIR/gen-$t"
        mkdir -p "$out"
        LAMBOOT_LIB_DIR="$DOCS_REPO/lib" "$DOCS_REPO/scripts/registry-to-man" "$DOCS_REPO/pve/tools/lamboot-$t" "$out" >/dev/null
        if ! diff <(normalize < "$DOCS_REPO/man/lamboot-$t.1") <(normalize < "$out/lamboot-$t.1") >/dev/null; then
            echo "man/lamboot-$t.1 differs from a fresh generation: run make man"
            failed=1
        fi
    done
    [ "$failed" -eq 0 ]
}

@test "every generated page has the sections the generator writes" {
    for f in "$DOCS_REPO"/man/lamboot-{backup,diagnose,doctor,esp,migrate,repair,signing-keys,toolkit,uki-build,nvram,pve-setup,pve-fleet,pve-migrate}.1; do
        for s in NAME SYNOPSIS DESCRIPTION SUBCOMMANDS "GLOBAL FLAGS" "EXIT STATUS" FILES ENVIRONMENT "SEE ALSO"; do
            grep -q "^\.SH \"\?$s" "$f" || { echo "$f has no $s section"; return 1; }
        done
    done
}

@test "every man page renders" {
    command -v man >/dev/null || skip "man isn't installed"
    for f in "$DOCS_REPO"/man/*; do
        run man -l "$f"
        [ "$status" -eq 0 ] || { echo "$f: man -l exits $status"; return 1; }
        [ -n "$output" ] || { echo "$f renders empty"; return 1; }
    done
}

@test "the hand-written pages carry the toolkit version of the library in their header" {
    v=$(grep -oE 'LAMBOOT_TOOLKIT_VERSION="[^"]+"' "$DOCS_REPO/lib/lamboot-toolkit-lib.sh" | head -1 | cut -d'"' -f2)
    grep -q "\"lamboot-tools $v\"" "$DOCS_REPO/man/lamboot-tools.7"
    grep -q "\"lamboot-tools $v\"" "$DOCS_REPO/man/lamboot-tools-schema.5"
}
