#!/usr/bin/env bats
# scripts/release-rehearsal.sh ships. In a tree without the development
# repository's files it skips them by name; in the development repository a
# missing one still fails.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$TREE"
    cp -r "$LBT_REPO"/. "$TREE/"
    rm -rf "$TREE/.git" "$TREE/publish" "$TREE/docs/"*.md "$TREE/docs/findings/_source"
    # verify-claims.sh has its own tests.
    printf '#!/bin/sh\nexit 0\n' > "$TREE/scripts/verify-claims.sh"
}

@test "without the development files the rehearsal names each as skipped and passes" {
    # The rehearsal requires the vendored binaries.
    lbt_unless_repacked vendor/bin
    rm -rf "$TREE/packaging/rpm" "$TREE/packaging/copr"
    run bash "$TREE/scripts/release-rehearsal.sh"
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    local f
    for f in docs/QUICK-START.md publish/build-tarball.sh publish/release-version.py packaging/copr/lamboot-tools.yml "packaging/rpm specs"; do
        [[ "$output" == *"skipped, not in this tree: $f"* ]] || { echo "no skip line for $f" >&2; echo "$output" >&2; false; }
    done
}

@test "in a development tree a missing document fails the rehearsal by name" {
    mkdir -p "$TREE/publish"
    run bash "$TREE/scripts/release-rehearsal.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"missing docs/QUICK-START.md"* ]]
}
