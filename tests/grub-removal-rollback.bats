#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: rollback. It reads the archive REMOVAL.json names
# and puts back the ESP directory byte for byte (through the snapshot library),
# the firmware entries with their original numbers, and the boot order. Packages
# come back from the cache when every one is cached, and the command is printed
# either way. It never touches a partition table.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

# Arm, reboot into LamBoot, let the one-shot remove GRUB.
removed() {
    grt_arm; [ "$status" -eq 0 ]
    grt_boot_ok
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")
    grt_call grub_removal_boot_step; [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    : > "$STUB_LOG"
}
rollback_typed() { grt_call_typed "${1:-restore-grub}" grub_removal_rollback "${@:2}"; }

@test "rollback reproduces the ESP byte for byte" {
    removed
    rollback_typed
    [ "$status" -eq 0 ]
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
}

@test "rollback replays the firmware entry with its original number and the old boot order" {
    removed
    rollback_typed
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")" == "$NV_BEFORE" ]
    grep -qxF 'MUTATE efibootmgr -q -c -b 0003 -d /dev/vda -p 1 -l \EFI\debian\shimx64.efi -L debian' "$STUB_LOG"
    grep -qxF 'MUTATE efibootmgr -q -o 0005,0003,0004,0001' "$STUB_LOG"
}

@test "rollback doesn't touch what else is on the ESP or in the firmware" {
    removed
    printf 'new\n' > "$ESP/loader/entries/new.conf"
    grt_nvram_add 0009 other '\EFI\other\x.efi'
    rollback_typed
    [ "$status" -eq 0 ]
    [ -f "$ESP/loader/entries/new.conf" ]
    grt_nvram_has 0009
}

@test "with the packages not cached rollback prints the install command and runs none" {
    removed
    rollback_typed
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"not in the package cache; run: apt-get install grub-efi-amd64=2.12-9 grub-efi-amd64-signed=1+2.12+9"* ]]
    ! grep -q '^MUTATE dpkg' "$STUB_LOG"
}

@test "with every package cached rollback reinstalls them from the cache" {
    removed
    mkdir -p "$LAMBOOT_GRUB_ROOT/var/cache/apt/archives"
    : > "$LAMBOOT_GRUB_ROOT/var/cache/apt/archives/grub-efi-amd64_2.12-9_amd64.deb"
    : > "$LAMBOOT_GRUB_ROOT/var/cache/apt/archives/grub-efi-amd64-signed_1+2.12+9_amd64.deb"
    rollback_typed
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"reinstalled from the package cache"* ]]
    grep -q "^MUTATE dpkg -i .*grub-efi-amd64_2.12-9_amd64.deb .*grub-efi-amd64-signed_1+2.12+9_amd64.deb" "$STUB_LOG"
}

@test "with only some packages cached nothing is installed and the command is printed" {
    removed
    mkdir -p "$LAMBOOT_GRUB_ROOT/var/cache/apt/archives"
    : > "$LAMBOOT_GRUB_ROOT/var/cache/apt/archives/grub-efi-amd64_2.12-9_amd64.deb"
    rollback_typed
    [[ "$stderr" == *"not in the package cache"* ]]
    ! grep -q '^MUTATE dpkg' "$STUB_LOG"
}

@test "rollback verifies afterwards: ROLLBACK.json validates, status says rolled back" {
    grt_require_jq
    removed
    rollback_typed
    arch=$(dirname "$(grt_removal_file)")
    grt_json_ok "$arch/ROLLBACK.json"
    [ "$(jq -r .result "$arch/ROLLBACK.json")" == restored ]
    [ "$(jq -r .entries_present "$arch/ROLLBACK.json")" == 1 ]
    grt_call grub_removal_status
    [[ "$output" == *"rolled back at 20"* ]]
}

@test "rollback declined: no word and no --yes, and --auto or --force alone don't answer" {
    removed
    grt_call grub_removal_rollback
    [ "$status" -eq 5 ]
    GRT_FLAGS="LAMBOOT_AUTO=1 LAMBOOT_FORCE=1" grt_call_typed yes grub_removal_rollback
    [ "$status" -eq 5 ]
    GRT_FLAGS="LAMBOOT_YES=1 LAMBOOT_AUTO=1" grt_call grub_removal_rollback
    [ "$status" -eq 5 ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "--yes answers the rollback the user named, with nothing on stdin" {
    removed
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"(confirmation given by --yes)"* ]]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
    grt_nvram_has 0003
}

@test "a tampered archive is refused before anything is written" {
    removed
    arch=$(dirname "$(grt_removal_file)")
    printf 'x\n' >> "$arch/esp/esp-tree.tar.gz"
    rollback_typed
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"don't verify"* ]]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "an archive whose own checksums changed is refused" {
    removed
    arch=$(dirname "$(grt_removal_file)")
    printf 'x\n' >> "$arch/nvram-entries.json"
    rollback_typed
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"checksums don't match"* ]]
    [ "$(grt_mutations)" == 0 ]
}

@test "a different ESP than the one GRUB was removed from is refused" {
    removed
    STUB_ESP_LSBLK='aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee vdb' rollback_typed
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"isn't the one GRUB was removed from"* ]]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
}

@test "an entry number that is taken by another loader is left alone: GRUB's entry comes back under a free one" {
    removed
    grt_nvram_add 0003 intruder '\EFI\intruder\x.efi'
    rollback_typed
    [ "$status" -eq 0 ]
    grep -q intruder "$STUB_NVRAM/entries/0003"
    grep -q '^MUTATE efibootmgr -q -c -b 0000 .*-l \\EFI\\debian\\shimx64.efi -L debian' "$STUB_LOG"
    grep -qxF 'MUTATE efibootmgr -q -o 0005,0000,0004,0001' "$STUB_LOG"
}

@test "rollback never calls a partition tool" {
    removed
    rollback_typed
    [ "$status" -eq 0 ]
    ! grep -qE '^(FORBIDDEN|sgdisk|sfdisk|wipefs|parted|dd) ' "$STUB_LOG"
}

@test "--dry-run changes nothing and says what it would do" {
    removed
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_call grub_removal_rollback
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"dry run: would restore"* ]]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "a removal that was only partly done rolls back too" {
    removed_partial() {
        grt_arm; [ "$status" -eq 0 ]
        grt_boot_ok
        STUB_FAIL=delete grt_call grub_removal_boot_step
        : > "$STUB_LOG"
    }
    removed_partial
    rollback_typed
    [ "$status" -eq 0 ]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
    grt_nvram_has 0003
}

@test "a removal made right now rolls back the same way" {
    grt_boot_ok
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    grt_call_typed remove-grub grub_removal_now "$ESP"; [ "$status" -eq 0 ]
    rollback_typed
    [ "$status" -eq 0 ]
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
}

@test "rollback can be pointed at the backup directory instead of the archive" {
    removed
    bdir=$(dirname "$(dirname "$(grt_removal_file)")")
    rollback_typed restore-grub "$bdir"
    [ "$status" -eq 0 ]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
}

@test "on an armed removal that hasn't run, rollback disarms it" {
    grt_arm; [ "$status" -eq 0 ]
    grt_call grub_removal_rollback
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "with no removal on record there is nothing to roll back (3)" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    grt_call grub_removal_rollback
    [ "$status" -eq 3 ]
}

@test "after a rollback the removal can be armed again" {
    removed
    rollback_typed; [ "$status" -eq 0 ]
    grt_arm
    [ "$status" -eq 0 ]
}

# efivar NUM OPTIONS-HEX: the entry's variable, with an empty device path.
efivar() {
    python3 -c 'import sys; open(sys.argv[1], "wb").write(bytes.fromhex("07000000010000000400" + "6700" "0000" + "7fff0400" + sys.argv[2]))' \
        "$LAMBOOT_EFIVARS_DIR/Boot$1-8be4df61-93ca-11d2-aa0d-00e098032b8c" "$2"
}

@test "rollback gives a removed entry its options back" {
    efivar 0003 570049004e00ff00
    removed
    rm -f "$LAMBOOT_EFIVARS_DIR"/Boot0003-*
    rollback_typed
    [ "$status" -eq 0 ]
    [ "$(cat "$STUB_NVRAM/options-0003")" = 570049004e00ff00 ]
}
