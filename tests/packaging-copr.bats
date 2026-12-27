#!/usr/bin/env bats
# Copr stays on standby: the project files and scripts are correct so a build
# would pass the day the maintainer says go, and nothing here contacts Copr.
#
# The chroot lists can be checked only against `copr-cli list-chroots` saved as
# packaging/copr/list-chroots.fixture. There's none yet: that check runs, and
# its skip says so, when Copr is taken off standby.

load support/helpers
load support/dev-only

COPR="$BATS_TEST_DIRNAME/../packaging/copr"

setup() {
    lbt_isolate_env
    lbt_checkout_only packaging/copr
}

@test "create-projects.sh prints one create and one build line per project, under the lamco group" {
    run "$COPR/create-projects.sh"
    [ "$status" -eq 0 ]
    [ "$(grep -c '^copr-cli create' <<<"$output")" -eq 2 ]
    [ "$(grep -c '^copr-cli build' <<<"$output")" -eq 2 ]
    grep -q '^copr-cli create .* @lamco/lamboot-tools$' <<<"$output"
    grep -q '^copr-cli create .* @lamco/lamboot-migrate$' <<<"$output"
    grep -q -- '--chroot fedora-rawhide-x86_64' <<<"$output"
}

@test "create-projects.sh runs nothing: a copr-cli on the PATH is never called" {
    lbt_stub copr-cli "echo called > '$BATS_TEST_TMPDIR/copr-called'"
    run "$COPR/create-projects.sh"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/copr-called" ]
}

@test "no script in packaging/copr or .copr runs copr-cli or reads a token" {
    ! grep -nE '^[[:space:]]*(copr-cli|curl|wget)' "$COPR"/*.sh "$BATS_TEST_DIRNAME/../.copr/Makefile"
    ! grep -hv '^[[:space:]]*#' "$COPR"/*.sh | grep -iE 'copr.*(token|api_key|\.config/copr)'
}

@test "the project files name the group's projects, an upload source and no live webhook" {
    grep -q '^project: "@lamco/lamboot-tools"' "$COPR/lamboot-tools.yml"
    grep -q '^project: "@lamco/lamboot-migrate"' "$COPR/lamboot-migrate.yml"
    grep -q '^source_type: upload' "$COPR/lamboot-tools.yml"
    ! grep -qE '^(build_hooks|webhook_url|source_build_method):' "$COPR"/*.yml
    grep -q 'ON STANDBY' "$COPR/lamboot-tools.yml"
}

@test "each project's spec exists and the chroots are the project file's" {
    local y spec
    for y in "$COPR"/*.yml; do
        spec=$(awk '/^spec:/ { print $2 }' "$y")
        [ -f "$BATS_TEST_DIRNAME/../$spec" ] || { echo "$y names $spec, which doesn't exist" >&2; false; }
        [ -n "$(awk '/^chroots:/ { on = 1; next } on && /^  - / { print; exit }' "$y")" ]
    done
}

@test "every chroot is one Copr offers, by the saved list-chroots fixture" {
    [ -f "$COPR/list-chroots.fixture" ] || skip "to check when Copr is taken off standby: save copr-cli list-chroots as packaging/copr/list-chroots.fixture"
    local y c
    for y in "$COPR"/*.yml; do
        while read -r c; do
            grep -q -- "$c" "$COPR/list-chroots.fixture" || { echo "$c isn't in the fixture ($y)" >&2; false; }
        done < <(awk '/^chroots:/ { on = 1; next } on && /^  - / { print $2; next } on { on = 0 }' "$y")
    done
}

@test "make-srpms.sh builds both source RPMs locally from tarballs" {
    lbt_need rpmbuild
    local ver mver stage="$BATS_TEST_TMPDIR/stage"
    ver=$(awk '/^Version:/ { print $2; exit }' "$LBT_REPO/packaging/rpm/lamboot-tools.spec")
    mver=$(awk '/^Version:/ { print $2; exit }' "$LBT_REPO/packaging/rpm/lamboot-migrate-standalone.spec")
    mkdir -p "$stage/lamboot-tools-$ver" "$stage/lamboot-migrate-$mver"
    echo x > "$stage/lamboot-tools-$ver/README.md"
    echo x > "$stage/lamboot-migrate-$mver/README.md"
    tar -C "$stage" -czf "$stage/lamboot-tools-$ver.tar.gz" "lamboot-tools-$ver"
    tar -C "$stage" -czf "$stage/lamboot-migrate-$mver.tar.gz" "lamboot-migrate-$mver"
    run "$COPR/make-srpms.sh" "$stage/lamboot-tools-$ver.tar.gz" "$stage/lamboot-migrate-$mver.tar.gz" "$BATS_TEST_TMPDIR/srpm"
    [ "$status" -eq 0 ] || { echo "$output" >&2; false; }
    ls "$BATS_TEST_TMPDIR"/srpm/lamboot-tools-"$ver"-*.src.rpm "$BATS_TEST_TMPDIR"/srpm/lamboot-migrate-"$mver"-*.src.rpm
}

@test ".copr/Makefile's srpm target is a source-RPM build and nothing else" {
    run make -n -f "$BATS_TEST_DIRNAME/../.copr/Makefile" srpm outdir=/nonexistent
    [ "$status" -eq 0 ]
    [[ "$output" == *"rpmbuild -bs"* ]]
    [[ "$output" != *"copr-cli"* ]]
}
