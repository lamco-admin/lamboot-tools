#!/usr/bin/env bats
# publish/build-standalone-migrate.sh: the standalone lamboot-migrate tarball
# holds a single-file tool that runs with no library, the same bytes come out
# for the same tree, and its README doesn't claim what the tool can't do.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    lbt_dev_only publish
    TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$TREE"
    cp -r "$LBT_REPO"/{publish,scripts,lib,tools,man,packaging} "$TREE/"
    cp "$LBT_REPO"/{LICENSE-MIT,LICENSE-APACHE} "$TREE/"
    mkdir -p "$TREE/tests"
    cp "$LBT_REPO"/tests/migrate-cli.bats "$LBT_REPO"/tests/migrate-guards.bats "$TREE/tests/" 2>/dev/null || true
}

@test "the tarball's tool runs from a clean environment with no library directory" {
    SOURCE_DATE_EPOCH=1700000000 run "$TREE/publish/build-standalone-migrate.sh"
    [ "$status" -eq 0 ]
    local tgz
    tgz=$(ls "$TREE"/build/standalone-migrate/lamboot-migrate-*.tar.gz "$TREE"/build/lamboot-migrate-*.tar.gz 2>/dev/null | head -1)
    [ -n "$tgz" ]
    mkdir -p "$BATS_TEST_TMPDIR/x"
    tar -xzf "$tgz" -C "$BATS_TEST_TMPDIR/x"
    run env -i PATH=/usr/bin:/bin HOME="$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR"/x/lamboot-migrate-*/bin/lamboot-migrate --version
    [ "$status" -eq 0 ]
    [[ "$output" == *lamboot-migrate* ]]
}

@test "two builds of the same tree are the same bytes" {
    SOURCE_DATE_EPOCH=1700000000 "$TREE/publish/build-standalone-migrate.sh" >/dev/null 2>&1
    local tgz first
    tgz=$(ls "$TREE"/build/standalone-migrate/lamboot-migrate-*.tar.gz "$TREE"/build/lamboot-migrate-*.tar.gz 2>/dev/null | head -1)
    first=$(sha256sum "$tgz" | cut -d' ' -f1)
    SOURCE_DATE_EPOCH=1700000000 "$TREE/publish/build-standalone-migrate.sh" >/dev/null 2>&1
    [ "$(sha256sum "$tgz" | cut -d' ' -f1)" = "$first" ]
}

@test "the generated README names no bootloader or method the tool lacks, and no Copr step" {
    ! grep -nE 'rEFInd|11-check|Three methods' "$TREE/publish/build-standalone-migrate.sh"
    ! grep -q 'copr-cli' "$TREE/publish/build-standalone-migrate.sh"
}

@test "the standalone spec's source is a release asset of lamboot-tools" {
    grep -q '^Source0:.*lamco-admin/lamboot-tools/releases/download/v%{toolkit_version}/%{name}-%{version}.tar.gz' \
        "$LBT_REPO/packaging/rpm/lamboot-migrate-standalone.spec"
}
