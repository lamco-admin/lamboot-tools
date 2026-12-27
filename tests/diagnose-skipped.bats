#!/usr/bin/env bats
# A check that didn't run is shown as skipped, with its reason, and counted as
# skipped. LABR-07: The text output gave it the pass tick (the marker followed
# only the severity), so a person reading a guest's output saw a green line for
# a check that never ran.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    dc_isolate
    dc_prepare diagnose-fedora-201
    SYS="$BATS_TEST_TMPDIR/sysclass"
    mkdir -p "$SYS/dmi/id"
    printf '_sys_class_dir() { printf %%s %q; }\n' "$SYS" >> "$DC_OVERRIDES"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    printf '%s\n' "American Megatrends" > "$SYS/dmi/id/bios_vendor"
    printf '%s\n' "Some Board" > "$SYS/dmi/id/product_name"
}

@test "a skipped check has no pass tick in the text output and says it was skipped, with its reason" {
    dc_run_human --category vm
    line=$(printf '%s\n' "$output" | grep 'not OVMF')
    [ -n "$line" ]
    [[ "$line" != *"✓"* ]]
    [[ "$line" == *"kipped"* ]]
    [[ "$line" == *"OVMF is the firmware LamBoot is tested on"* ]]
}

@test "a check that passed keeps the tick" {
    dc_run_human --category vm
    printf '%s\n' "$output" | grep 'Virtualization' | grep -q '✓'
}

@test "the closing line counts the skipped checks, and the JSON status stays skip" {
    dc_run_human --category vm
    printf '%s\n' "$output" | grep -qE 'Result: [0-9]+ passed, 0 warning, 0 failed, 1 skipped'
    dc_run --category vm
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "vm.ovmf_version") | .status')" = skip ]
}

@test "a skipped check shown under --min-severity or --quiet is still not a tick" {
    dc_run_human --category vm --min-severity info
    ! printf '%s\n' "$output" | grep 'not OVMF' | grep -q '✓'
}

@test "with no ESP mounted the loader signature check doesn't say it needs root" {
    printf 'detect_esp() { return 1; }\n' >> "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --category secure_boot
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "secure_boot.signature.bootloader") | .status == "skip" and .context.reason == "no ESP"' >/dev/null
}
