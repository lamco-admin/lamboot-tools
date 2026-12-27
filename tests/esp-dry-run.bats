#!/usr/bin/env bats
# lamboot-esp deploy --dry-run must change nothing (T1-08). On the 2026-12-24
# lab guest it replaced the real LamBoot binary with a 13-byte dummy and left a
# read-only ESP read-write. Every test compares a hashed listing of the ESP
# before and after.

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    SRC="$BATS_TEST_TMPDIR/dist"
    rh_dist "$SRC"
    rh_esp_installed
    rh_mount_esp
}

esp() { run --separate-stderr bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

@test "deploy --dry-run leaves the ESP tree byte for byte unchanged" {
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    after=$(rh_tree "$RH_ESP")
    [ "$before" = "$after" ]
    grep -q 'REAL-LAMBOOT-BINARY-v1' "$RH_ESP/EFI/LamBoot/lambootx64.efi"
}

@test "deploy --dry-run on an empty ESP creates nothing, not even the LamBoot directory" {
    rm -rf "$RH_ESP"; mkdir -p "$RH_ESP"
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [ -z "$(find "$RH_ESP" -mindepth 1)" ]
}

@test "deploy --dry-run does not remount, mount or unmount anything" {
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [ -z "$(rh_calls '^(mount|umount|sync|fsck)')" ]
}

@test "deploy --dry-run leaves a read-only ESP read-only (T1-28)" {
    rh_mount_esp "ro,relatime,fmask=0077,dmask=0077"
    before=$(cat "$RH_MNT")
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [ "$before" = "$(cat "$RH_MNT")" ]
    [ -z "$(rh_calls '^mount')" ]
}

@test "deploy --dry-run says what it would do and prints no success line" {
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would"*"lambootx64.efi"* ]]
    [[ "$stderr" != *"Deployed "* ]]
    [[ "$stderr" == *"nothing was changed"* ]]
}

@test "deploy --dry-run plan names the files that differ and the files that already match" {
    cp "$SRC/EFI/LamBoot/modules/m2.efi" "$RH_ESP/EFI/LamBoot/modules/m2.efi"
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"replace"*"EFI/LamBoot/lambootx64.efi"* ]]
    [[ "$stderr" == *"unchanged"*"EFI/LamBoot/modules/m2.efi"* ]]
    [[ "$stderr" == *"add"*"EFI/LamBoot/modules/m1.efi"* || "$stderr" == *"replace"*"EFI/LamBoot/modules/m1.efi"* ]]
}

@test "deploy --dry-run --json is one valid envelope with dry_run true and no backup directory" {
    lbt_need jq
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run --json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e '.dry_run == true and .backup_dir == null' >/dev/null
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.dry_run != true)] | length == 0' >/dev/null
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "deploy --dry-run with a missing destination file is not a failure" {
    rm "$RH_ESP/EFI/LamBoot/policy.toml"
    esp deploy --esp "$RH_ESP" --src "$SRC" --dry-run
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/policy.toml" ]
}

@test "the same deploy without --dry-run does change the ESP (the comparison is not vacuous)" {
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    [ "$status" -eq 0 ]
    [ "$before" != "$(rh_tree "$RH_ESP")" ]
    grep -q 'NEW-LAMBOOT-BINARY' "$RH_ESP/EFI/LamBoot/lambootx64.efi"
}
