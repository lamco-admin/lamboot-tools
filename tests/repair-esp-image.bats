#!/usr/bin/env bats
# The image of the ESP partition that lamboot-repair saves before fsck.fat -a,
# and `rollback --restore-image`, which writes it back. A plain file stands in
# for the partition; the stub fsck.fat writes into it, as a repair would.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0 STUB_FSCK_WRITES=1
    BEFORE="$BATS_TEST_TMPDIR/partition.before"
    cp "$RH_ESP_DEV" "$BEFORE"
}

run_dir() { ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-2* | head -n 1; }
fsck_ran() { rh_calls '^fsck.fat -a' | wc -l; }
full_disk() {
    printf '#!/bin/bash\nprintf "Filesystem 1B-blocks Used Available Capacity Mounted\\n/dev/x 1000 0 1000 0%% /\\n"\n' > "$BATS_TEST_TMPDIR/stubs/df"
    chmod +x "$BATS_TEST_TMPDIR/stubs/df"
}
rollback() { rh_repair rollback "$@" </dev/null; }
# repaired: a run that repaired the filesystem, then the ESP used again.
repaired() {
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    : > "$STUB_LOG"
}

@test "the image is saved before fsck.fat -a, from the unmounted partition, and is named in the report" {
    rh_repair --auto --json </dev/null
    [ "$status" -eq 0 ]
    [ "$(fsck_ran)" -eq 1 ]
    ! cmp -s "$RH_ESP_DEV" "$BEFORE"
    gzip -dc "$(run_dir)/esp/esp-image.img.gz" | cmp - "$BEFORE"
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.esp.image_saved")] | length == 1' >/dev/null
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "an ESP found unmounted is imaged before its repair too" {
    : > "$RH_MNT"
    export RH_ESP_UNMOUNTED=1 STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV"
    printf '/dev/vda1 / ext4 defaults 0 1\nUUID=AAAA-BBBB %s vfat umask=0077 0 1\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto --yes </dev/null
    [ "$(fsck_ran)" -eq 1 ]
    gzip -dc "$(run_dir)/esp/esp-image.img.gz" | cmp - "$BEFORE"
}

@test "no room for the image: the repair is refused with exit 4 and the ESP is not unmounted" {
    full_disk
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 4 ]
    [ "$(fsck_ran)" -eq 0 ]
    [ -z "$(rh_calls '^umount')" ]
    [[ "$stderr" == *"free; fsck.fat was not run"* ]]
    cmp "$RH_ESP_DEV" "$BEFORE"
}

@test "an image that can't be saved: the ESP is mounted again and fsck.fat -a never runs" {
    chmod 000 "$RH_ESP_DEV"
    [ ! -r "$RH_ESP_DEV" ] || skip "the test user reads any file"
    rh_repair --auto </dev/null
    chmod 600 "$RH_ESP_DEV"
    [ "$status" -ne 0 ]
    [ "$(fsck_ran)" -eq 0 ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "--dry-run says the image would be saved and writes nothing" {
    rh_repair --dry-run </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would save an image of $RH_ESP_DEV (262144 bytes)"* ]]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
    cmp "$RH_ESP_DEV" "$BEFORE"
}

@test "--dry-run with no room says the repair would be refused, exit 4" {
    full_disk
    rh_repair --dry-run </dev/null
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"fsck.fat was not run"* ]]
}

@test "a plain rollback says the filesystem repair is not undone and names the flag" {
    repaired
    cp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    rollback --yes --json
    [[ "$stderr" == *"Not undone"*"--restore-image"* ]]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.rollback.fsck_not_undone")] | length == 1' >/dev/null
    cmp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    [ -z "$(rh_calls '^umount')" ]
}

@test "rollback --restore-image with the word typed restores the partition byte for byte and mounts it as it was" {
    repaired
    rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 0 ]
    cmp "$RH_ESP_DEV" "$BEFORE"
    [ "$(rh_calls '^umount' | wc -l)" -eq 1 ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "without --yes both words are asked: rollback, then overwrite" {
    repaired
    run --separate-stderr bash -c 'printf "rollback\noverwrite\n" | timeout 30 bash "$1" "$2" rollback --restore-image' _ "$RH_ASROOT" "$RH_REPAIR"
    [ "$status" -eq 0 ]
    cmp "$RH_ESP_DEV" "$BEFORE"
}

@test "no flag answers the overwrite: --yes, --auto and --force decline with exit 5" {
    repaired
    cp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    rollback --restore-image --yes --auto --force
    [ "$status" -eq 5 ]
    cmp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    [ -z "$(rh_calls '^umount')" ]
}

@test "a partition with another PARTUUID is refused with exit 4, nothing changed" {
    repaired
    cp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    STUB_PARTUUID=9999-9999 rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"not the same partition"* ]]
    cmp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    [ -z "$(rh_calls '^umount')" ]
}

@test "a partition of another size is refused with exit 4" {
    repaired
    truncate -s 131072 "$RH_ESP_DEV"
    rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"not the same partition"* ]]
}

@test "an image that was changed is refused with exit 4" {
    repaired
    printf 'x' >> "$(run_dir)/esp/esp-image.img.gz"
    rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 4 ]
    ! cmp -s "$RH_ESP_DEV" "$BEFORE"
}

@test "a busy ESP is left as it is: exit 4 and the partition is not written" {
    repaired
    cp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    STUB_BUSY=1 rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 4 ]
    cmp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "--restore-image --dry-run shows the overwrite and the word, and changes nothing" {
    repaired
    cp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    rollback --restore-image --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"overwrite the ESP partition"*"overwrite"* ]]
    cmp "$RH_ESP_DEV" "$BATS_TEST_TMPDIR/partition.after"
    [ -z "$(rh_calls '^umount')" ]
}

@test "a run with other ESP changes: the plain rollback restores the files, the flagged one the partition" {
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    repaired
    [ -f "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
    rollback --yes
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
    ! cmp -s "$RH_ESP_DEV" "$BEFORE"
    rh_repair_typed overwrite rollback --restore-image --yes
    [ "$status" -eq 0 ]
    cmp "$RH_ESP_DEV" "$BEFORE"
}

@test "a run that saved no image: --restore-image is exit 6" {
    export STUB_FSCK_N_RC=0
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --auto </dev/null
    rollback --restore-image --yes
    [ "$status" -eq 6 ]
}

@test "--restore-image on another command is a usage error" {
    rh_repair --restore-image </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"belongs to rollback"* ]]
}
