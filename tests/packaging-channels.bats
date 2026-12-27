#!/usr/bin/env bats
# The staged PPA source package and the Homebrew formula. Both are local files
# for a public step the maintainer approves later; nothing here signs, uploads
# or contacts Launchpad, Homebrew or GitHub.

load support/helpers
load support/dev-only

PPA="$BATS_TEST_DIRNAME/../packaging/ppa/make-ppa-source.sh"
FORMULA="$BATS_TEST_DIRNAME/../packaging/homebrew/lamboot-tools.rb"

setup() {
    lbt_isolate_env
    lbt_checkout_only packaging/homebrew/lamboot-tools.rb
}

release_tarball() {
    local ver="$1" dest="$2" src="$BATS_TEST_DIRNAME/.."
    "$src/scripts/stage-release-tree" "$dest/lamboot-tools-$ver"
    tar -C "$dest" -czf "$dest/lamboot-tools-$ver.tar.gz" "lamboot-tools-$ver"
}

@test "the PPA source package builds unsigned, for one series, without the prebuilt binaries" {
    lbt_need dpkg-buildpackage
    release_tarball 0.10.0 "$BATS_TEST_TMPDIR/rel"
    run "$PPA" "$BATS_TEST_TMPDIR/rel/lamboot-tools-0.10.0.tar.gz" noble "$BATS_TEST_TMPDIR/out"
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    local dsc
    dsc=$(ls "$BATS_TEST_TMPDIR"/out/*.dsc)
    [[ "$dsc" == *"lamboot-tools_0.10.0+ds-1~ppa1~noble1.dsc" ]]
    grep -q '^Version: 0.10.0+ds-1~ppa1~noble1' "$dsc"
    ! grep -q 'vendor/bin' "$dsc"
    mkdir -p "$BATS_TEST_TMPDIR/x"
    (cd "$BATS_TEST_TMPDIR/x" && dpkg-source -x "$dsc" >/dev/null)
    [ ! -e "$BATS_TEST_TMPDIR"/x/lamboot-tools-*/vendor/bin ]
    [ ! -e "$BATS_TEST_TMPDIR"/x/lamboot-tools-*/tools/lamboot-inspect ]
    [ -f "$BATS_TEST_TMPDIR"/x/lamboot-tools-*/packaging/lib-files.txt ]
}

@test "the PPA script signs nothing and uploads nothing" {
    ! grep -hv '^[[:space:]]*#' "$PPA" | grep -E '^[[:space:]]*(debsign|dput|dupload|gpg)\b'
    ! grep -n 'curl\|wget\|launchpad' "$PPA" | grep -v '^.*#'
}

@test "the PPA script refuses a series that isn't a release name" {
    run "$PPA" /nonexistent.tar.gz "No Good"
    [ "$status" -ne 0 ]
}

@test "the formula names the signed tarball, a checksum that can't match until it is filled in, and a test" {
    grep -q 'releases/download/v[0-9.]*/lamboot-tools-[0-9.]*\.tar\.gz' "$FORMULA"
    grep -qE '^  sha256 "0{64}"' "$FORMULA"
    grep -q 'license any_of: \["MIT", "Apache-2.0"\]' "$FORMULA"
    grep -q 'depends_on :linux' "$FORMULA"
    grep -q '^  test do' "$FORMULA"
    grep -q 'ENABLE_UNITS=0' "$FORMULA"
}

@test "the formula's own install line puts the aarch64 binaries in an aarch64 prefix and runs from it" {
    local pfx="$BATS_TEST_TMPDIR/prefix"
    run make -C "$LBT_REPO" install PREFIX="$pfx" VENDOR_ARCH=aarch64 ENABLE_UNITS=0 BUILD_DIR="$BATS_TEST_TMPDIR/build"
    [ "$status" -eq 0 ]
    [ "$(sha256sum "$pfx/bin/lamboot-capcheck" | cut -d' ' -f1)" = "$(sha256sum "$LBT_REPO/vendor/bin/aarch64/lamboot-capcheck" | cut -d' ' -f1)" ]
    run env -i PATH=/usr/bin:/bin HOME="$BATS_TEST_TMPDIR" "$pfx/bin/lamboot-toolkit" --version
    [ "$status" -eq 0 ]
}

@test "the formula's version is the release version" {
    local want
    want=$(awk -F'"' '/^version = / { print $2; exit }' "$LBT_REPO/packaging/release.toml")
    grep -q "releases/download/v${want}/lamboot-tools-${want}.tar.gz" "$FORMULA"
}
