#!/usr/bin/env bats
# What a finding, the summary line and the JSON say after the step that
# repaired the finding.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
    CRASH="$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    STATE="$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
}

@test "after a crash loop is reset the summary says pass, in text and JSON" {
    printf '\x07\x00\x00\x00\x02' > "$STATE"
    printf '\x07\x00\x00\x00\x03' > "$CRASH"
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"Repaired: LamBoot in a crash loop"* ]]
    [[ "$output" == *"0 critical, 0 error, 0 warning"*"status: pass | exit code: 0"* ]]
    printf '\x07\x00\x00\x00\x03' > "$CRASH"
    rh_repair --auto --json </dev/null
    printf '%s' "$output" | jq -e '.summary.status == "pass" and .summary.findings_by_severity.critical == 0' >/dev/null
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "repair.lamboot.crash_loop") | .status == "pass" and .severity == "info"' >/dev/null
}

@test "a repaired fallback is no longer listed as failed" {
    rm "$BOOT/BOOTX64.EFI"
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"status: pass | exit code: 0"* ]]
}

@test "a BIOS system with nothing wrong: information, exit 3, status not failed" {
    RH_FIRMWARE=bios rh_repair --auto --json
    [ "$status" -eq 3 ]
    printf '%s' "$output" | jq -e '(.findings[] | select(.id == "repair.boot_mode.bios") | .severity == "info" and .status == "skip") and .summary.findings_by_severity.critical == 0 and .summary.status != "fail"' >/dev/null
}

@test "a BIOS system without an ESP is nothing to do, not a critical problem" {
    RH_FIRMWARE=bios RH_ESP_UNMOUNTED=1 rh_repair --auto --json
    [ "$status" -eq 3 ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.esp.not_found")] | length == 0' >/dev/null
}

@test "a real problem on a BIOS system still counts" {
    rm "$BOOT/BOOTX64.EFI"
    RH_FIRMWARE=bios rh_repair --auto
    [ "$status" -eq 0 ]
    [ -f "$BOOT/BOOTX64.EFI" ]
    [[ "$output" == *"status: pass | exit code: 0"* ]]
}
