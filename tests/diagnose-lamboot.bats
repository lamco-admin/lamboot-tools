#!/usr/bin/env bats
# What diagnose says about LamBoot itself: the crash counter against the policy
# threshold (T5-03; decisions 7 and 8), the version against the range the
# toolkit was tested with (T5-11) and the boot report (T5-24).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

# with_vars NAME=VALUE...: set LamBoot variables in the prepared fixture.
with_vars() {
    local kv
    for kv in "$@"; do dc_write_efivar "$BATS_TEST_TMPDIR/fx/efivars" "${kv%%=*}" "${kv#*=}"; done
}

set_threshold() {
    printf 'crash_threshold = %s\n' "$1" > "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/policy.toml"
}

counter_finding() { dc_fjq 'select(.id == "vm.lamboot_crash_counter") | "\(.severity) \(.status)"'; }

@test "a crash counter of 2 is a warning when the threshold is the default 3, not an error (decision 8)" {
    dc_prepare diagnose-opensuse-130-btrfs
    with_vars LamBootState=2 LamBootCrashCount=2
    dc_run --category vm
    [ "$(counter_finding)" = "warning warn" ]
    [ "$status" -eq 0 ]
}

@test "a counter at the threshold is an error, and 14 on VM 130 still is" {
    dc_prepare diagnose-opensuse-130-btrfs
    with_vars LamBootState=1 LamBootCrashCount=3
    dc_run --category vm
    [ "$(counter_finding)" = "error fail" ]
    [ "$status" -eq 2 ]
    with_vars LamBootCrashCount=14
    dc_run --category vm
    [ "$(counter_finding)" = "error fail" ]
}

@test "a counter of 0 or 1 says nothing about the counter" {
    dc_prepare diagnose-opensuse-130-btrfs
    with_vars LamBootState=2 LamBootCrashCount=1
    dc_run --category vm
    [ -z "$(counter_finding)" ]
}

@test "the threshold comes from policy.toml on the ESP, between 1 and 10" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_threshold 5
    with_vars LamBootState=2 LamBootCrashCount=3
    dc_run --category vm
    [ -z "$(counter_finding)" ]
    with_vars LamBootCrashCount=4
    dc_run --category vm
    [ "$(counter_finding)" = "warning warn" ]
    with_vars LamBootCrashCount=5
    dc_run --category vm
    [ "$(counter_finding)" = "error fail" ]
    set_threshold 50
    with_vars LamBootCrashCount=9
    dc_run --category vm
    [ "$(counter_finding)" = "warning warn" ]
    set_threshold 0
    with_vars LamBootCrashCount=3
    dc_run --category vm
    [ "$(counter_finding)" = "error fail" ]
}

@test "the finding says which threshold it used" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_threshold 4
    with_vars LamBootState=2 LamBootCrashCount=4
    dc_run --category vm
    echo "$output" | jq -e '.findings[] | select(.id == "vm.lamboot_crash_counter") | .context.threshold == 4 and .context.counter == 4 and (.message | test("threshold 4"))' >/dev/null
}

@test "state 3 is the reserved CrashLoop value: reported, not critical, and the counter decides (decision 7)" {
    dc_prepare diagnose-opensuse-130-btrfs
    with_vars LamBootState=3 LamBootCrashCount=0
    dc_run --category vm
    echo "$output" | jq -e '.findings[] | select(.id == "vm.lamboot_state") | .severity == "warning" and (.title | test("reserved"))' >/dev/null
    [ "$status" -eq 0 ]
}

@test "the installed LamBoot's version is read from the binary and compared with the tested range (T5-11)" {
    dc_prepare diagnose-arch-101-grub
    printf 'LAMBOOT_VERSION=0.16.1\0' >> "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/lambootx64.efi"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .status == "pass" and .severity == "info" and .context.installed == "0.16.1" and .context.tested_min == "0.16.0"' >/dev/null
}

@test "a LamBoot newer than the tested range is a warning, an older one too" {
    dc_prepare diagnose-arch-101-grub
    printf 'LAMBOOT_VERSION=0.99.0\0' >> "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/lambootx64.efi"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .status == "warn" and .severity == "warning" and (.title | test("newer"))' >/dev/null
    rm -rf "$BATS_TEST_TMPDIR/fx"
    dc_prepare diagnose-opensuse-130-btrfs
    printf 'LAMBOOT_VERSION=0.2.0\0' >> "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/lambootx64.efi"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .status == "warn" and (.title | test("older"))' >/dev/null
}

@test "the running version comes from the LamBootVersion variable, and a difference from the installed one is said" {
    dc_prepare diagnose-arch-101-grub
    printf 'LAMBOOT_VERSION=0.17.1\0' >> "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/lambootx64.efi"
    with_vars LamBootVersion=0.16.1
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .context.running == "0.16.1" and .context.installed == "0.17.1" and (.message | test("reboot"))' >/dev/null
}

@test "the version from the variable alone is enough, and no version anywhere is a skip" {
    dc_prepare diagnose-arch-101-grub
    with_vars LamBootVersion=0.17.1
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .status == "pass" and .context.running == "0.17.1"' >/dev/null
    rm -f "$BATS_TEST_TMPDIR/fx/efivars/LamBootVersion-"*
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.version") | .status == "skip"' >/dev/null
}

@test "the boot report is read: a valid one passes, a newer schema and invalid JSON are warnings (T5-24, LAB-07)" {
    dc_prepare diagnose-arch-101-grub
    local rep="$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/reports/boot.json"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.boot_report") | .status == "pass" and .context.schema_version == 1' >/dev/null
    printf '{"schema_version": 2}\n' > "$rep"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.boot_report") | .status == "warn" and (.title | test("newer"))' >/dev/null
    printf '{"schema_version": 1, "path": "\\EFI\\Linux"}\n' > "$rep"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.boot_report") | .status == "warn" and .severity == "warning" and (.title | test("not valid JSON"))' >/dev/null
}

@test "a boot report with no schema_version is an older LamBoot's, said as info" {
    dc_prepare diagnose-arch-101-grub
    printf '{"entry_id": "x"}\n' > "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/reports/boot.json"
    dc_run --category lamboot
    echo "$output" | jq -e '.findings[] | select(.id == "lamboot.boot_report") | .status == "pass" and (.message | test("schema_version"))' >/dev/null
}
