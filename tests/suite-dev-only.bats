#!/usr/bin/env bats
# The dev-only skips (support/dev-only.bash): they can't happen in the
# development repository, and no test invents its own.

load support/dev-only

@test "in the development repository every dev-only subject is present" {
    [ -e "$LBT_DEV_ONLY_ROOT/CLAUDE.md" ] || lbt_dev_only publish
    local p missing=""
    for p in "${LBT_DEV_ONLY[@]}"; do
        [ -e "$LBT_DEV_ONLY_ROOT/$p" ] || missing+=" $p"
    done
    [ -z "$missing" ] || { echo "missing:$missing" >&2; false; }
}

@test "a subject missing from a development tree fails the test instead of skipping it" {
    mkdir -p "$BATS_TEST_TMPDIR/dev"
    : > "$BATS_TEST_TMPDIR/dev/CLAUDE.md"
    run lbt_dev_only publish "$BATS_TEST_TMPDIR/dev"
    [ "$status" -eq 1 ]
    [[ "$output" == *"publish is missing from the development repository"* ]]
}

@test "one subject left is enough to know the tree for the development repository" {
    mkdir -p "$BATS_TEST_TMPDIR/dev/publish"
    run lbt_dev_only docs/handoff "$BATS_TEST_TMPDIR/dev"
    [ "$status" -eq 1 ]
}

@test "no test file has its own skip for publish/ or the specs" {
    run grep -rnE 'skip "[^"]*(publish/|the spec)' "$LBT_DEV_ONLY_ROOT/tests" --include='*.bats' --exclude=suite-dev-only.bats
    [ "$status" -eq 1 ] || { echo "$output" >&2; false; }
}

# helper NAME PATH ROOT: the helper with skip stood in for, so its skip is
# something to assert on rather than this test's own.
helper() {
    run bash -c 'skip() { echo "SKIP: $*"; exit 0; }; source "$1"; "$2" "$3" "$4"' _ \
        "$LBT_DEV_ONLY_ROOT/tests/support/dev-only.bash" "$@"
}

@test "a file the tarball leaves out skips there and fails in a checkout" {
    mkdir -p "$BATS_TEST_TMPDIR/tar" "$BATS_TEST_TMPDIR/co/.github"
    helper lbt_checkout_only packaging/deb "$BATS_TEST_TMPDIR/co"
    [ "$status" -eq 1 ]
    [[ "$output" == *"packaging/deb is missing from the repository"* ]]
    helper lbt_checkout_only packaging/deb "$BATS_TEST_TMPDIR/tar"
    [ "$status" -eq 0 ]
    [[ "$output" == "SKIP: packaging/deb is in the repository"* ]]
}

@test "a file is excused only by the Debian source that leaves it out" {
    mkdir -p "$BATS_TEST_TMPDIR/deb/debian"
    printf 'Files-Excluded:\n vendor/bin\n' > "$BATS_TEST_TMPDIR/deb/debian/copyright"
    helper lbt_unless_repacked tools/lamboot-inspect "$BATS_TEST_TMPDIR/deb"
    [ "$status" -eq 1 ]
    helper lbt_unless_repacked vendor/bin/x86_64 "$BATS_TEST_TMPDIR/deb"
    [ "$status" -eq 0 ]
    [[ "$output" == "SKIP: vendor/bin/x86_64 is left out"* ]]
}
