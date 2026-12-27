#!/usr/bin/env bats
# scripts/registry-to-man writes the same page for the same tree: the date is
# the build's, no clock time or path is stamped in, and an apostrophe is the
# groff quote that lintian accepts.

load support/helpers

GEN="$BATS_TEST_DIRNAME/../scripts/registry-to-man"

setup() {
    lbt_isolate_env
    OUT="$BATS_TEST_TMPDIR/man"
}

@test "the date comes from SOURCE_DATE_EPOCH and nothing else" {
    SOURCE_DATE_EPOCH=1700000000 run "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT"
    [ "$status" -eq 0 ]
    grep -q '^\.TH "LAMBOOT-ESP" "1" "2023-11-14" ' "$OUT/lamboot-esp.1"
}

@test "two runs a moment apart give the same bytes" {
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT" >/dev/null
    cp "$OUT/lamboot-esp.1" "$BATS_TEST_TMPDIR/first.1"
    sleep 1
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT" >/dev/null
    cmp "$OUT/lamboot-esp.1" "$BATS_TEST_TMPDIR/first.1"
}

@test "the page is the same when the tool is read through a copy at another path" {
    mkdir -p "$BATS_TEST_TMPDIR/elsewhere"
    cp "$LBT_REPO/tools/lamboot-esp" "$BATS_TEST_TMPDIR/elsewhere/lamboot-esp"
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT" >/dev/null
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$BATS_TEST_TMPDIR/elsewhere/lamboot-esp" "$OUT/b" >/dev/null
    cmp "$OUT/lamboot-esp.1" "$OUT/b/lamboot-esp.1"
}

@test "no clock time and no filesystem path is stamped into the page" {
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT" >/dev/null
    ! grep -qE '^\.\\" Generated:' "$OUT/lamboot-esp.1"
    ! grep -q "$LBT_REPO" "$OUT/lamboot-esp.1"
    ! grep -q "$BATS_TEST_TMPDIR" "$OUT/lamboot-esp.1"
}

@test "an apostrophe is written as the groff quote, never backslash-apostrophe" {
    local t f
    for t in lamboot-esp lamboot-doctor lamboot-migrate lamboot-backup; do
        SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/$t" "$OUT" >/dev/null
    done
    for f in "$OUT"/*.1; do
        ! grep -q "\\\\'" "$f" || { echo "backslash-apostrophe in $f" >&2; false; }
    done
}

@test "the toolkit page carries the toolkit version" {
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-toolkit" "$OUT" >/dev/null
    local v
    v=$(grep -oE 'LAMBOOT_TOOLKIT_VERSION="[^"]*"' "$LBT_REPO/lib/lamboot-toolkit-lib.sh" | head -1 | cut -d'"' -f2)
    grep -q "\"lamboot-toolkit $v\"" "$OUT/lamboot-toolkit.1"
}

@test "a Python tool's page is generated the same way" {
    SOURCE_DATE_EPOCH=1700000000 run "$GEN" "$LBT_REPO/tools/lamboot-nvram" "$OUT"
    [ "$status" -eq 0 ]
    grep -q '^\.TH "LAMBOOT-NVRAM" "1" "2023-11-14" ' "$OUT/lamboot-nvram.1"
}

@test "the generator leaves nothing behind in the temporary directory" {
    mkdir -p "$TMPDIR"
    SOURCE_DATE_EPOCH=1700000000 "$GEN" "$LBT_REPO/tools/lamboot-esp" "$OUT" >/dev/null
    [ -z "$(find "$TMPDIR" -type f)" ]
}
