#!/usr/bin/env bats
# scripts/stage-release-tree: the release tarball holds every file `make install`
# reads. Every channel builds from that tarball, so a file it lacks is a file no
# package has. The script writes the tree the tarball is made of, which needs
# neither the release checks nor the sibling repository.

load support/helpers

setup() {
    lbt_isolate_env
}

installed_from() {
    make -C "$1" --no-print-directory ENABLE_UNITS=0 BUILD_DIR="$BATS_TEST_TMPDIR/build-$2" \
        install DESTDIR="$BATS_TEST_TMPDIR/$2" PREFIX=/usr >"$BATS_TEST_TMPDIR/$2.log" 2>&1 || return 1
    make -C "$1" --no-print-directory install-pve DESTDIR="$BATS_TEST_TMPDIR/$2" PREFIX=/usr >>"$BATS_TEST_TMPDIR/$2.log" 2>&1
}

@test "the tarball's tree installs the same files as the checkout" {
    run timeout 120 "$LBT_REPO/scripts/stage-release-tree" "$BATS_TEST_TMPDIR/stage"
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    installed_from "$LBT_REPO" from-checkout
    installed_from "$BATS_TEST_TMPDIR/stage" from-tarball || { tail -5 "$BATS_TEST_TMPDIR/from-tarball.log" >&2; false; }
    diff <(cd "$BATS_TEST_TMPDIR/from-checkout" && find . ! -type d | sort) \
        <(cd "$BATS_TEST_TMPDIR/from-tarball" && find . ! -type d | sort)
}
