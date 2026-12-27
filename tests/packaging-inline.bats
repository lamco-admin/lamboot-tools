#!/usr/bin/env bats
# scripts/inline-tool: a single-file tool must carry every library file it
# loads, and run with no library directory at all.

load support/helpers

INLINE="$BATS_TEST_DIRNAME/../scripts/inline-tool"
CORE_TOOLS="lamboot-diagnose lamboot-esp lamboot-backup lamboot-repair lamboot-migrate lamboot-doctor lamboot-toolkit lamboot-uki-build lamboot-signing-keys"

setup() {
    lbt_isolate_env
    OUT="$BATS_TEST_TMPDIR/inlined"
    mkdir -p "$OUT"
}

build() { "$INLINE" "$LBT_REPO/tools/$1" > "$OUT/$1" && chmod +x "$OUT/$1"; }

@test "every core tool inlines, parses and answers --version with no library directory" {
    local t
    for t in $CORE_TOOLS; do
        build "$t"
        bash -n "$OUT/$t"
        run env -i PATH=/usr/bin:/bin HOME="$BATS_TEST_TMPDIR" LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/does-not-exist" "$OUT/$t" --version
        [ "$status" -eq 0 ] || { echo "$t --version exited $status: $output" >&2; false; }
    done
}

@test "an inlined tool names every library it carries" {
    build lamboot-esp
    grep -q '^# ── BEGIN esp-deploy.sh' "$OUT/lamboot-esp"
    build lamboot-repair
    grep -q '^# ── BEGIN lamboot-varstore.sh' "$OUT/lamboot-repair"
    build lamboot-backup
    grep -q '^# ── BEGIN lamboot-esp-snapshot.sh' "$OUT/lamboot-backup"
    grep -q '^# ── BEGIN lamboot-varstore.sh' "$OUT/lamboot-backup"
    build lamboot-doctor
    grep -q '^# ── BEGIN lamboot-capcheck-bridge.sh' "$OUT/lamboot-doctor"
}

@test "every inlined tool prints its help with no library directory" {
    local t
    for t in $CORE_TOOLS; do
        build "$t"
        run env -i PATH=/usr/bin:/bin HOME="$BATS_TEST_TMPDIR" LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/does-not-exist" "$OUT/$t" --help
        [ "$status" -eq 0 ] || { echo "$t --help exited $status: $output" >&2; false; }
    done
}

@test "every source_lib_file name in every tool is a file in lib/" {
    local t n
    for t in "$LBT_REPO"/tools/lamboot-* "$LBT_REPO"/pve/tools/lamboot-*; do
        [ -f "$t" ] || continue
        for n in $(grep -ohE 'source_lib_file[[:space:]]+[A-Za-z0-9._-]+\.sh' "$t" | awk '{ print $2 }'); do
            [ -f "$LBT_REPO/lib/$n" ] || { echo "$t loads $n, which is not in lib/" >&2; false; }
        done
    done
}

@test "a library file a tool starts to load is inlined with no change to the script" {
    local tree="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$tree"
    cp -r "$LBT_REPO"/{scripts,lib,tools} "$tree/"
    printf '#!/bin/bash\nnew_engine_marker() { :; }\n' > "$tree/lib/lamboot-new-engine.sh"
    awk '{ print } /^LAMBOOT_TOOL_VERSION=/ && !d { print "source_lib_file lamboot-new-engine.sh || exit 7"; d = 1 }' \
        "$tree/tools/lamboot-uki-build" > "$tree/tools/uki.new"
    mv "$tree/tools/uki.new" "$tree/tools/lamboot-uki-build"
    run "$tree/scripts/inline-tool" "$tree/tools/lamboot-uki-build"
    [ "$status" -eq 0 ]
    [[ "$output" == *"new_engine_marker"* ]]
}

@test "an unknown library name is an error, not a silent gap" {
    local tree="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$tree"
    cp -r "$LBT_REPO"/{scripts,lib,tools} "$tree/"
    printf 'source_lib_file lamboot-missing.sh\n' >> "$tree/tools/lamboot-esp"
    run "$tree/scripts/inline-tool" "$tree/tools/lamboot-esp"
    [ "$status" -ne 0 ]
}
