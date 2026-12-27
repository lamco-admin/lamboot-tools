#!/usr/bin/env bats
# lamboot-diagnose's gating and filtering flags: --fail-on (D1), --min-severity
# (D2), category words, aliases and the = form (D4), the closing lines (D8),
# --with-remediation, and the small behaviors of T2-22. The fixtures are the lab
# guests, so "a warning-only host" is VM 140 (Secure Boot off in setup mode) and
# "an error-only host" is VM 130 with Secure Boot turned on (an unsigned bare
# LamBoot at the fallback path).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

set_secure_boot() {
    printf '\x07\x00\x00\x00\x0'"$1" > "$BATS_TEST_TMPDIR/fx/efivars/SecureBoot-$(dc_guid SecureBoot)"
}

@test "--fail-on warning: a warning-only host exits 0 by default and 2 with --fail-on warning (D1)" {
    dc_scan diagnose-fedora-140-setupmode --category secure_boot
    [ "$status" -eq 0 ]
    dc_run --category secure_boot --fail-on warning
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.summary.fail_on == "warning" and .exit_code == 2 and .summary.status == "fail"' >/dev/null
}

@test "--fail-on critical on an error-only host exits 0, and the default error exits 2" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_run --category esp
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.summary.fail_on == "error" and .summary.findings_by_severity.critical == 0 and .summary.findings_by_severity.error == 1' >/dev/null
    dc_run --category esp --fail-on critical
    [ "$status" -eq 0 ]
}

@test "--fail-on none never fails, whatever the findings" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_run --category esp --fail-on none
    [ "$status" -eq 0 ]
}

@test "--fail-on info doesn't turn passes into failures" {
    dc_scan diagnose-fedora-201 --category secure_boot --fail-on info
    [ "$status" -eq 0 ]
}

@test "--fail-on=error is the same as --fail-on error, and a missing or unknown level is exit 1 at once (D1)" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run --category secure_boot --fail-on=warning
    [ "$status" -eq 2 ]
    local start=$SECONDS
    run --separate-stderr timeout 3 lamboot-diagnose-driver --fail-on bogus
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"none, info, warning, error, critical"* ]]
    run --separate-stderr timeout 3 lamboot-diagnose-driver --fail-on
    [ "$status" -eq 1 ]
    [ $(( SECONDS - start )) -lt 6 ]
}

@test "--min-severity warning hides the info findings from the list and counts them (D2)" {
    dc_scan diagnose-fedora-140-setupmode
    local total info
    total=$(echo "$output" | jq '.findings | length')
    info=$(echo "$output" | jq '[.findings[] | select(.severity == "info")] | length')
    dc_run --min-severity warning
    echo "$output" | jq -e --argjson t "$total" --argjson i "$info" \
        '.summary.min_severity == "warning" and .summary.findings_hidden == $i and .summary.findings_total == $t and ([.findings[] | select(.severity == "info")] | length == 0) and (.findings | length) + .summary.findings_hidden == $t' >/dev/null
    echo "$output" | jq -e '.summary.findings_by_severity.info == '"$info" >/dev/null
}

@test "--min-severity never changes the exit code" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_run --category esp --min-severity critical
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '[.findings[]] | length == 0' >/dev/null
    echo "$output" | jq -e '.summary.findings_by_severity.error == 1' >/dev/null
}

@test "--min-severity on the text output drops the pass lines and says how many it hid" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run_human --category secure_boot --min-severity warning --no-color
    [[ "$output" != *"✓"* ]]
    [[ "$output" == *"⚠ Secure Boot is disabled"* ]]
    [[ "$output" == *"finding(s) below warning hidden by --min-severity"* ]]
    [[ "$output" == *"Summary: 0 critical, 0 error, 2 warning,"* ]]
}

@test "--min-severity with an unknown level is exit 1" {
    dc_prepare diagnose-fedora-140-setupmode
    run --separate-stderr timeout 3 lamboot-diagnose-driver --min-severity loud
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"info, warning, error, critical"* ]]
}

@test "--category=nvram and the words nvram and secureboot select the real categories (D4)" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run --category=nvram
    [ "$(dc_fjq '.category' | sort -u)" = "boot_entries" ]
    dc_run nvram
    [ "$(dc_fjq '.category' | sort -u)" = "boot_entries" ]
    dc_run --category secureboot
    [ "$(dc_fjq '.category' | sort -u)" = "secure_boot" ]
    dc_run secureboot esp
    [ "$(dc_fjq '.category' | sort -u | tr '\n' ' ')" = "esp secure_boot " ]
}

@test "a leading category word works for every category, and all runs everything" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run all
    [ "$(dc_fjq '.category' | sort -u | wc -l)" -ge 9 ]
    dc_run esp
    [ "$(dc_fjq '.category' | sort -u)" = "esp" ]
    dc_run --category all --category esp
    [ "$(dc_fjq '.category' | sort -u | wc -l)" -ge 9 ]
}

@test "an unknown category is exit 1 with the list, for --category, --skip and a bare word (T2-22)" {
    dc_prepare diagnose-fedora-140-setupmode
    local args
    for args in "--category bogus" "--category=bogus" "--skip bogus" "bogus"; do
        # shellcheck disable=SC2086
        run --separate-stderr timeout 3 lamboot-diagnose-driver --json $args
        [ "$status" -eq 1 ] || { echo "$args: $status" >&2; return 1; }
        [[ "$stderr" == *"unknown category 'bogus'"* && "$stderr" == *"boot_entries"* ]]
    done
}

@test "the = form works for --esp, --skip and --id" {
    dc_prepare diagnose-fedora-140-setupmode
    run --separate-stderr lamboot-diagnose-driver --json --esp="$BATS_TEST_TMPDIR/fx/esp" --id=esp.mounted
    [ "$(dc_fjq '.id')" = "esp.mounted" ]
    dc_run --skip=secure_boot --skip=fstab --skip=esp
    [ "$(dc_fjq '.category' | sort -u | grep -c -e secure_boot -e fstab -e '^esp$' || true)" -eq 0 ]
}

@test "the closing lines: a result line, and the one command to run next (D8)" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_run_human --category esp --no-color
    [[ "$output" == *"Summary: 0 critical, 1 error"* ]]
    [[ "$output" == *"Result: "* ]]
    [[ "$output" == *"(7 checks)"* || "$output" == *" checks)"* ]]
    [[ "$output" == *"Next: sudo lamboot-repair --auto"* ]]
}

@test "a clean scan has a result line and no next step" {
    dc_prepare diagnose-fedora-201
    dc_run_human --category secure_boot --no-color
    [[ "$output" == *"Result: "* ]]
    [[ "$output" != *"Next:"* ]]
}

@test "--with-remediation: the fix block for a warning by default, and for every finding with the flag" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run_human --category secure_boot --no-color
    [[ "$output" == *"Fix: Review the Secure Boot state and keys"* ]]
    [[ "$output" != *"No action needed"* ]]
    dc_run_human --category secure_boot --no-color --with-remediation
    [[ "$output" == *"No action needed"* ]]
}

@test "--with-remediation fills remediation for info findings in the JSON" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run --category secure_boot --with-remediation
    echo "$output" | jq -e '[.findings[] | select(.severity == "info") | .remediation.summary] | all(. == "No action needed")' >/dev/null
    dc_run --category secure_boot
    echo "$output" | jq -e '[.findings[] | select(.severity == "info") | .remediation] | all(. == {})' >/dev/null
}

@test "a bare -- ends the options" {
    dc_prepare diagnose-fedora-140-setupmode
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" --category esp --
    [ "$status" -eq 0 ]
}

@test "diagnose says it is read-only when handed --force, --yes or --auto" {
    dc_prepare diagnose-fedora-140-setupmode
    dc_run --category esp --force
    [[ "$stderr" == *"makes no changes: --force has no effect"* ]]
}

@test "--esp that isn't a directory is exit 1, and one that isn't a mount point is a skip, not 'not vfat' (T2-22)" {
    dc_prepare diagnose-fedora-140-setupmode
    run --separate-stderr timeout 3 lamboot-diagnose-driver --json --esp /var/tmp/lbtools-w5b/no-such-dir
    [ "$status" -eq 1 ]
    dc_stub findmnt 'exit 1'
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.filesystem") | .status == "skip" and .severity == "info"' >/dev/null
}

@test "efibootmgr missing: exit 7 when boot_entries was asked for by name, one skipped check in the full scan (T2-22)" {
    dc_prepare diagnose-fedora-140-setupmode
    # The scan asks "command -v efibootmgr"; the driver's overrides answer no.
    cat >> "$DC_OVERRIDES" <<'OVR'
command() { if [[ "$1 $2" == "-v efibootmgr" ]]; then return 1; fi; builtin command "$@"; }
OVR
    dc_run --category nvram
    [ "$status" -eq 7 ]
    dc_run --category boot_entries --category esp
    [ "$status" -eq 7 ]
    dc_run
    echo "$output" | jq -e '.findings[] | select(.id == "boot_entries.count") | .status == "skip" and .severity == "warning"' >/dev/null
}
