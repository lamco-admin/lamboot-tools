#!/usr/bin/env bats
# lamboot-inspect.service beside LamBoot's lamboot-mark-success.service (LABV-07):
# systemd must be able to order the two without deleting a start job.

bats_require_minimum_version 1.5.0
load support/helpers

setup() {
    lbt_need systemd-analyze
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    UNITS="$BATS_TEST_TMPDIR/units"
    mkdir -p "$UNITS/multi-user.target.wants"
    cp "$REPO/systemd/lamboot-inspect.service" "$REPO/tests/fixtures/small/units/lamboot-mark-success.service" "$UNITS/"
    ln -s ../lamboot-inspect.service ../lamboot-mark-success.service "$UNITS/multi-user.target.wants/"
}

@test "the two units and the targets have no ordering cycle" {
    run env SYSTEMD_UNIT_PATH="$UNITS:" systemd-analyze verify graphical.target "$UNITS/lamboot-inspect.service" "$UNITS/lamboot-mark-success.service"
    [[ "$output" != *"ordering cycle"* ]] || { echo "$output" >&2; return 1; }
}

@test "lamboot-inspect still starts after lamboot-mark-success and at boot" {
    grep -q '^After=.*lamboot-mark-success.service' "$REPO/systemd/lamboot-inspect.service"
    grep -q '^WantedBy=multi-user.target' "$REPO/systemd/lamboot-inspect.service"
    grep -q '^Conflicts=shutdown.target' "$REPO/systemd/lamboot-inspect.service"
}
