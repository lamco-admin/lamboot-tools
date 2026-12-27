#!/usr/bin/env bats
# lamboot-migrate rollback where the firmware's entries can't be used (BIOS
# boot, no efibootmgr, unreadable variables) and from a system that isn't the
# converted one (live media).

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$DISK"
    export STUB_BACKING_DISKS="$DISK"
}

converted_backup() {
    dir=$(migrate_to_uefi_backup "$DISK")
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=gpt
}

rollback_it() { migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir"; }

@test "rollback works on a BIOS boot, where efibootmgr fails" {
    converted_backup
    export MIG_FIRMWARE=bios STUB_EFIBOOTMGR_FAIL=1
    rollback_it
    [ "$status" -eq 0 ]
    cmp <(head -c 1048576 "$DISK") "$dir/mbr-raw.bin"
    cmp "$LAMBOOT_ETC_ROOT/etc/fstab" "$dir/fstab.pre-rewrite"
    [[ "$output" == *"boot entries can't be read or changed"* ]]
    [[ "$output" == *"BIOS"* ]]
}

@test "rollback works when efibootmgr is not installed" {
    converted_backup
    export MIG_FIRMWARE=uefi MIG_NO_TOOLS=efibootmgr
    rm "$BATS_TEST_TMPDIR/stubs/efibootmgr"
    rollback_it
    [ "$status" -eq 0 ]
    [[ "$output" == *"efibootmgr isn't installed"* ]]
}

@test "rollback works when the firmware variables cannot be read, and records it" {
    converted_backup
    export MIG_FIRMWARE=uefi STUB_EFIBOOTMGR_FAIL=1
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --json
    [ "$status" -eq 0 ]
    [[ "$output" == *"migrate.rollback.nvram_unavailable"* ]]
    [ -z "$(stub_calls_of efibootmgr | grep -- --delete-bootnum)" ]
}

@test "the safety backup of a rollback holds the disk's first MiB, its table and the files" {
    converted_backup
    cp <(head -c 1048576 "$DISK") "$BATS_TEST_TMPDIR/before.bin"
    printf 'UUID=now / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    export STUB_EFIBOOTMGR_FAIL=1
    rollback_it
    [ "$status" -eq 0 ]
    safety=$(echo "$LAMBOOT_BACKUP_ROOT"/lamboot-rollback-*)
    cmp "$safety/disk-first-mib.bin" "$BATS_TEST_TMPDIR/before.bin"
    [ -s "$safety/disk-partition-table.gpt" ]
    grep -q 'UUID=now' "$safety/files$LAMBOOT_ETC_ROOT/etc/fstab"
    (cd "$safety" && sha256sum -c --quiet SHA256SUMS)
}

@test "rollback of another system's disk restores that system's files, not this one's" {
    converted_backup
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK"
    export STUB_UUID_DEVICE="${DISK}1"
    printf 'format 1\nmethod A\nroot_uuid abcd-1234\nroot_part 1\n' > "$dir/run-state.txt"
    target="$LAMBOOT_ETC_ROOT/mnt/lamboot-target"
    mkdir -p "$target/etc/default"
    printf 'UUID=converted / ext4 defaults 0 1\n' > "$target/etc/fstab"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
    cmp "$target/etc/fstab" "$dir/fstab.pre-rewrite"
    grep -q 'UUID=0a0b0c0d' "$LAMBOOT_ETC_ROOT/etc/fstab"
    stub_calls_of mount | grep -qF "${DISK}1 $target"
}

@test "rollback of another system's disk refuses before writing when its root cannot be found" {
    converted_backup
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "status on a BIOS boot with a failing efibootmgr finishes" {
    export STUB_EFIBOOTMGR_FAIL=1 STUB_PTTYPE=gpt
    migrate_run status
    [ "$status" -eq 0 ]
}

@test "verify on a BIOS boot with a failing efibootmgr reports, without crashing" {
    converted_backup
    export STUB_EFIBOOTMGR_FAIL=1
    migrate_run verify
    [[ "$output" == *"efibootmgr failed"* ]]
    [[ "$output" == *"Check 11"* ]]
}

# ── another system's files, never this one's ─────────────────────────────

running_tree() { (cd "$LAMBOOT_ETC_ROOT" && find etc boot -type f -print0 2>/dev/null | sort -z | xargs -0 -r sha256sum); }

# live_backup: the backup of a converted disk that isn't the running one, with
# every kind of file a rollback puts back.
live_backup() {
    converted_backup
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK" STUB_UUID_DEVICE="${DISK}1"
    migrate_converted_disk "$DISK"
    mkdir -p "$TARGET/etc/kernel" "$TARGET/etc/systemd/system/multi-user.target.wants" "$TARGET/boot/efi/EFI/BOOT"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/kernel" "$LAMBOOT_ETC_ROOT/etc/systemd/system" "$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT"
    printf 'now\n' > "$TARGET/etc/kernel/cmdline"
    printf 'mine\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    printf 'before\n' > "$dir/kernel-cmdline.pre"
    UNIT=etc/systemd/system/lamboot-migrate-boot-entry.service
    : > "$TARGET/$UNIT"; : > "$LAMBOOT_ETC_ROOT/$UNIT"
    printf 'added\n' > "$TARGET/boot/efi/EFI/BOOT/grubx64.efi"
    printf 'added\n' > "$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT/grubx64.efi"
    printf '%s EFI/BOOT/grubx64.efi\n' "$(sha256sum < "$TARGET/boot/efi/EFI/BOOT/grubx64.efi" | cut -d' ' -f1)" > "$dir/esp-added.txt"
    export STUB_ESP_PARTTYPES="${DISK}2 c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
}

# Without the mounted target, which the harness keeps under the same root.
running_files() { running_tree | grep -v ' mnt/'; }

@test "a rollback from live media changes the converted system and none of this one's files" {
    live_backup
    before=$(running_files)
    migrate_run_stdin rollback rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$before" = "$(running_files)" ]
    cmp "$TARGET/etc/fstab" "$dir/fstab.pre-rewrite"
    cmp "$TARGET/etc/kernel/cmdline" "$dir/kernel-cmdline.pre"
    cmp "$TARGET/etc/default/grub" "$dir/default-grub"
    [ ! -e "$TARGET/$UNIT" ]
}

@test "a rollback from live media removes the added files from the converted system's ESP" {
    live_backup
    migrate_run_stdin rollback rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    stub_calls_of mount | grep -qF "${DISK}2 $TARGET/boot/efi"
    [ ! -e "$TARGET/boot/efi/EFI/BOOT/grubx64.efi" ]
    [ -e "$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT/grubx64.efi" ]
}

@test "a dry run of a rollback from live media mounts read-only and changes nothing" {
    live_backup
    before=$(cd "$TARGET" && find . -type f -print0 | sort -z | xargs -0 sha256sum)
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$before" = "$(cd "$TARGET" && find . -type f -print0 | sort -z | xargs -0 sha256sum)" ]
    [ -z "$(stub_calls_of mount | grep -- '-o rw')" ]
}

@test "a Method B run stopped before Phase 5b rolls back without its root filesystem being visible" {
    converted_backup
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK"
    rm "$dir/fstab.pre-rewrite" "$dir/default-grub"
    printf 'format 1\nmethod B\nroot_uuid gone-0000\n' > "$dir/run-state.txt"
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt disk-identity.txt > SHA256SUMS)
    before=$(running_files)
    migrate_run_stdin rollback rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp <(head -c 1048576 "$DISK") "$dir/mbr-raw.bin"
    [ "$before" = "$(running_files)" ]
    [ -z "$(stub_calls_of mount)" ]
}
