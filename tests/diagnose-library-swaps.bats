#!/usr/bin/env bats
# lamboot-diagnose and lamboot-doctor use the library's functions where they
# had copies of their own (document 28): the offline target check, the
# severity rank, the finding emitter with its --min-severity filter, the exit
# code, the JSON envelope with fail_on, min_severity and findings_hidden, the
# crash threshold and the running LamBoot version. A copy that comes back
# would drift from the library again, so the source is checked too.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    dc_isolate
}

@test "neither tool defines a function the library has" {
    local f
    for f in _offline_target_check _sev_rank scan_finding _diag_exit_code _diag_print_envelope _crash_threshold _lamboot_running_version _loader_kind _same_file _diag_print_findings; do
        ! grep -qE "^$f\(\) \{" "$DC_REPO/tools/lamboot-diagnose" || { echo "diagnose still defines $f" >&2; return 1; }
    done
    ! grep -q DIAG_SBAT_PARSER "$DC_REPO/tools/lamboot-diagnose"
    ! grep -qE '^_offline_target_check\(\) \{' "$DC_REPO/tools/lamboot-doctor"
    ! grep -qE 'STATE_DIR="/var/lib/lamboot-doctor"' "$DC_REPO/tools/lamboot-doctor"
}

@test "an offline target that isn't there is exit 4 from both tools, in the library's words" {
    run --separate-stderr "$DC_REPO/tools/lamboot-diagnose" --offline "$BATS_TEST_TMPDIR/nonesuch" --json
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"does not exist"* || "$output" == *"does not exist"* ]]
    run --separate-stderr "$DC_REPO/tools/lamboot-doctor" --offline "$BATS_TEST_TMPDIR/nonesuch" --json
    [ "$status" -eq 4 ]
}

@test "the envelope carries the whole scan's counts with fail_on, min_severity and findings_hidden" {
    dc_prepare diagnose-fedora-201
    dc_run --category esp --min-severity warning --fail-on warning
    printf '%s' "$output" | jq -e '.summary | has("fail_on") and has("min_severity") and has("findings_hidden") and .fail_on == "warning" and .min_severity == "warning"' >/dev/null
    local hidden listed
    hidden=$(printf '%s' "$output" | jq -r '.summary.findings_hidden')
    listed=$(printf '%s' "$output" | jq -r '.findings | length')
    [ "$hidden" -gt 0 ]
    [ "$(printf '%s' "$output" | jq -r '.summary.findings_total')" -eq $((hidden + listed)) ]
    printf '%s' "$output" | jq -e 'all(.findings[]; .severity != "info")' >/dev/null
}

@test "a bad --fail-on or --min-severity is a usage error" {
    dc_prepare diagnose-fedora-201
    dc_run --fail-on loud
    [ "$status" -eq 1 ]
    dc_run --min-severity none
    [ "$status" -eq 1 ]
}

@test "the crash threshold comes from policy.toml on the ESP through the library, and is capped at 10" {
    dc_prepare diagnose-fedora-201
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot"
    printf '[security]\ncrash_threshold = 25\n' > "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/policy.toml"
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; lamboot_crash_threshold "$2"' _ "$DC_REPO" "$BATS_TEST_TMPDIR/fx/esp"
    [ "$output" = 10 ]
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; lamboot_crash_threshold ""' _ "$DC_REPO"
    [ "$output" = 3 ]
}
