#!/usr/bin/env bats
# lamboot-capcheck exits 2 when its audit has a warning and no failure (LAB-09:
# checks_warn 1, checks_fail 0, summary.exit_code 2, on six lab guests). The
# bridge reads capcheck's JSON and never its exit status, so a warnings-only
# audit gives the doctor a warning to show and nothing else. The audit in the
# fixture is that real run, from the Fedora guest.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

AUDIT="$BATS_TEST_DIRNAME/fixtures/small/diagnose-common/capcheck-audit-warn-only.json"

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

capcheck_exits() {
    dc_stub lamboot-capcheck "cat '$AUDIT'; exit $1"
}

@test "the real warnings-only audit gives one warning finding, whatever status capcheck exits with" {
    local rc
    for rc in 0 2; do
        capcheck_exits "$rc"
        run env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; source "$1/lib/lamboot-capcheck-bridge.sh"; capcheck_emit_diagnose_findings' _ "$DC_REPO"
        [ "$status" -eq 0 ]
        [ "$(printf '%s' "$output" | jq -r '[.[] | select(.severity == "warning")] | length')" = 1 ]
        [ "$(printf '%s' "$output" | jq -r '[.[] | select(.severity == "error" or .severity == "critical")] | length')" = 0 ]
    done
}

@test "the doctor ends the same way for a capcheck that exits 2 on a warning and one that exits 0" {
    local rc want="" got
    for rc in 0 2; do
        capcheck_exits "$rc"
        dc_canned_diagnose '[]'
        run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" lamboot-doctor-driver --auto </dev/null
        got="$status"
        [ -n "$want" ] || want="$got"
        [ "$got" = "$want" ]
    done
    [ "$want" -eq 0 ]
}

@test "the warning is shown as a manual step and nothing is run for it" {
    capcheck_exits 2
    dc_canned_diagnose '[]'
    run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" lamboot-doctor-driver --auto </dev/null
    [[ "$stderr" == *"capcheck.domain.dmi-quirks.match"* ]]
    [[ "$stderr" == *"user action"* ]]
    [[ "$stderr" != *"Applying:"* ]]
}
