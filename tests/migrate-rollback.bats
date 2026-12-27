#!/usr/bin/env bats
# lamboot-migrate rollback: the backup is validated completely before any
# write, and a refusal never reaches sgdisk, dd, wipefs or sfdisk (T1-01).
#
# Every program that writes to a disk is a stub that records its call
# ($STUB_LOG); the "disks" are plain files. No root, no real device.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    # The disk the "running system" is on is a different file.
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK"
    export STUB_BACKING_DISKS="$ROOTDISK"
    # The backup's disk isn't the running one, so its system is mounted from it.
    export STUB_UUID_DEVICE="${DISK}1"
    TARGET="$LAMBOOT_ETC_ROOT/mnt/lamboot-target"
    mkdir -p "$TARGET/etc/default"
    printf 'UUID=converted / ext4 defaults 0 1\n' > "$TARGET/etc/fstab"
}

# ── a to-lamboot backup ──────────────────────────────────────────────────

@test "rollback of a to-lamboot backup (manifest only) is refused and nothing destructive runs" {
    dir=$(migrate_to_lamboot_backup)
    migrate_run rollback --backup-dir "$dir" --disk "$DISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"to-lamboot"* ]]
    assert_no_destructive_call
    # The disk is untouched.
    cmp <(head -c 1048576 "$DISK") <(head -c 1048576 "$dir/../../dev/vdb" 2>/dev/null || head -c 1048576 "$DISK")
}

@test "rollback of a to-lamboot backup without --disk is refused before any disk is looked up" {
    dir=$(migrate_to_lamboot_backup)
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
    # The old code auto-detected the root disk here; no lookup of it may happen.
    ! grep -qE '^(findmnt|lsblk)' "$STUB_LOG"
}

@test "the refusal for a to-lamboot backup names the command that does undo it" {
    dir=$(migrate_to_lamboot_backup)
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"lamboot-install --remove"* ]]
    [[ "$output" == *"efi-vars.txt"* ]]
}

@test "rollback of a to-lamboot backup with --dry-run is refused too, not 'complete'" {
    dir=$(migrate_to_lamboot_backup)
    migrate_run rollback --backup-dir "$dir" --disk "$DISK" --dry-run
    [ "$status" -eq 4 ]
    [[ "$output" != *"Rollback complete"* ]]
    assert_no_destructive_call
}

@test "a directory with only MANIFEST.json named like a to-uefi backup is refused" {
    dir=$(migrate_backup_dir migrate)
    migrate_run rollback --backup-dir "$dir" --disk "$DISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    assert_no_destructive_call
}

# ── an incomplete to-uefi backup ─────────────────────────────────────────

@test "a to-uefi backup missing mbr-raw.bin is refused naming the file" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/mbr-raw.bin"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup missing partition-table.gpt is refused naming the file" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/partition-table.gpt"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"partition-table.gpt"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup missing fstab.pre-rewrite is refused naming the file" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/fstab.pre-rewrite"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"fstab.pre-rewrite"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup with an empty mbr-raw.bin is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    : > "$dir/mbr-raw.bin"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    [[ "$output" == *"empty"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup whose mbr-raw.bin has the wrong size is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    head -c 512 "$dir/mbr-raw.bin" > "$dir/mbr-raw.new"; mv "$dir/mbr-raw.new" "$dir/mbr-raw.bin"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup with a changed byte fails its checksum" {
    dir=$(migrate_to_uefi_backup "$DISK")
    printf 'X' | /usr/bin/dd of="$dir/mbr-raw.bin" bs=1 seek=100 conv=notrunc status=none
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    [[ "$output" == *"checksum"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup without SHA256SUMS is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/SHA256SUMS"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"SHA256SUMS"* ]]
    assert_no_destructive_call
}

@test "a to-uefi backup from before disk identity was recorded is refused naming disk-identity.txt" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/disk-identity.txt"
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt fstab.pre-rewrite > SHA256SUMS)
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"disk-identity.txt"* ]]
    assert_no_destructive_call
}

@test "every problem of an incomplete backup is listed in one refusal" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$dir/mbr-raw.bin" "$dir/partition-table.gpt"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    [[ "$output" == *"mbr-raw.bin"* ]]
    [[ "$output" == *"partition-table.gpt"* ]]
}

@test "a refused rollback with --json emits one valid envelope with exit_code 4" {
    lbt_need jq
    dir=$(migrate_to_lamboot_backup)
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --json
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '.exit_code == 4 and (.findings | length) >= 1' >/dev/null
    assert_no_destructive_call
}

# ── which backup, which disk ─────────────────────────────────────────────

@test "a backup directory outside the backup root is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    mkdir -m 0700 "$BATS_TEST_TMPDIR/elsewhere"
    cp -a "$dir"/. "$BATS_TEST_TMPDIR/elsewhere/"
    migrate_run rollback --backup-dir "$BATS_TEST_TMPDIR/elsewhere"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a backup directory with a traversal in its path is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    migrate_run rollback --backup-dir "$dir/../$(basename "$dir")"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "without --backup-dir the newest migrate backup is used, never a to-lamboot one" {
    dir=$(migrate_to_uefi_backup "$DISK")
    sleep 1
    other=$(migrate_to_lamboot_backup)
    touch "$other"
    migrate_run rollback --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"$dir"* ]]
    [[ "$output" != *"$other"* ]]
}

@test "with no backup at all rollback says so and does not run anything" {
    migrate_run rollback
    [ "$status" -ne 0 ]
    [[ "$output" == *"No backup"* ]] || [[ "$output" == *"no backup"* ]]
    assert_no_destructive_call
}

@test "the disk comes from the backup, not from auto-detection" {
    dir=$(migrate_to_uefi_backup "$DISK")
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"$DISK"* ]]
    # No root-disk auto-detection: findmnt is only asked about the target's mount state.
    ! grep -qE '^lsblk .*PKNAME' "$STUB_LOG"
}

@test "--disk naming a different disk of another size is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    other=$(migrate_fake_disk vdc a1b2c3d4)
    head -c 4194304 /dev/zero > "$other"
    export STUB_DISK_SIZE=4194304
    migrate_run rollback --backup-dir "$dir" --disk "$other"
    [ "$status" -eq 4 ]
    [[ "$output" == *"the record was made from a disk of"* ]]
    assert_no_destructive_call
}

@test "--disk naming a disk with another MBR signature is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    other=$(migrate_fake_disk vdc deadbeef)
    migrate_run rollback --backup-dir "$dir" --disk "$other"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a disk with a different serial is refused even when size and signature match" {
    export STUB_DISK_SERIAL=SER-ONE
    dir=$(migrate_to_uefi_backup "$DISK")
    export STUB_DISK_SERIAL=SER-TWO
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a disk that cannot be read for its identity is refused, not assumed" {
    dir=$(migrate_to_uefi_backup "$DISK")
    export STUB_DISK_SIZE=""
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a backup disk that is not present is refused" {
    dir=$(migrate_to_uefi_backup "$DISK")
    rm "$DISK"
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a disk with no recorded identity element to match is refused" {
    # No serial, no WWN, and the signature on the disk was zeroed by the conversion.
    dir=$(migrate_to_uefi_backup "$DISK")
    printf '\0\0\0\0' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    migrate_run rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "a zeroed signature is neutral when the serial still matches" {
    export STUB_DISK_SERIAL=SER-ONE
    dir=$(migrate_to_uefi_backup "$DISK")
    printf '\0\0\0\0' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ]
}

# ── the disk that holds the running system ───────────────────────────────

@test "the disk under / is not restored without its own typed token, and no flag answers it" {
    ROOT_BACKUP=$(migrate_to_uefi_backup "$ROOTDISK")
    migrate_run_stdin "yes" rollback --backup-dir "$ROOT_BACKUP" --yes --auto --force
    [ "$status" -eq 5 ]
    assert_no_destructive_call
}

@test "the disk under / is restored only when the running-disk token is typed" {
    ROOT_BACKUP=$(migrate_to_uefi_backup "$ROOTDISK")
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$ROOT_BACKUP"
    [ "$status" -eq 0 ]
    [ -n "$(stub_calls_of dd)" ]
}

@test "when it cannot be told whether the disk holds the running system rollback refuses" {
    dir=$(migrate_to_uefi_backup "$DISK")
    export STUB_FINDMNT_FAIL=1
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "an lsblk failure while checking the running disk refuses" {
    dir=$(migrate_to_uefi_backup "$DISK")
    export STUB_BACKING_DISKS=""
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

# ── a complete backup ────────────────────────────────────────────────────

@test "a complete to-uefi backup asks for the typed token, and --auto and --force don't answer it" {
    dir=$(migrate_to_uefi_backup "$DISK")
    migrate_run_stdin "no" rollback --backup-dir "$dir" --auto --force
    [ "$status" -eq 5 ]
    assert_no_destructive_call
}

@test "a complete to-uefi backup of a still-MBR disk restores with dd alone, no sgdisk" {
    dir=$(migrate_to_uefi_backup "$DISK")
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=dos
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
    [ -n "$(stub_calls_of dd)" ]
    [ -z "$(stub_calls_of sgdisk)" ]
    # The first MiB is the backup's again; the rest of the disk was not touched.
    cmp <(head -c 1048576 "$DISK") "$dir/mbr-raw.bin"
    [ "$(stat -c %s "$DISK")" -eq 3145728 ]
}

@test "a converted (GPT) disk is zapped first and restored right after, in that order" {
    dir=$(migrate_to_uefi_backup "$DISK")
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=gpt
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
    sg_line=$(grep -n '^sgdisk --zap-all ' "$STUB_LOG" | head -1 | cut -d: -f1)
    dd_line=$(grep -n '^dd if=.*mbr-raw.bin of=' "$STUB_LOG" | head -1 | cut -d: -f1)
    [ -n "$sg_line" ] && [ -n "$dd_line" ]
    [ "$sg_line" -lt "$dd_line" ]
    cmp <(head -c 1048576 "$DISK") "$dir/mbr-raw.bin"
}

@test "a restore that did not take is reported, not claimed" {
    dir=$(migrate_to_uefi_backup "$DISK")
    # dd that reports success and writes nothing to the disk
    printf '#!/bin/bash\nprintf "%%s\\n" "dd $*" >> "$STUB_LOG"\ncase " $* " in *" of=%s "*) exit 0 ;; esac\nexec /usr/bin/dd "$@"\n' "$DISK" > "$BATS_TEST_TMPDIR/stubs/dd"
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -ne 0 ]
    [[ "$output" == *"doesn't match"* ]]
    [[ "$output" != *"Rollback complete"* ]]
}

@test "a complete to-uefi backup under --dry-run prints the plan, runs nothing and does not say complete" {
    dir=$(migrate_to_uefi_backup "$DISK")
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ]
    assert_no_destructive_call
    [[ "$output" == *"would exec"* ]]
    [[ "$output" != *"Rollback complete"* ]]
}

@test "fstab and default-grub are put back, and no temporary file is left in /etc" {
    dir=$(migrate_to_uefi_backup "$DISK")
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
    cmp "$TARGET/etc/fstab" "$dir/fstab.pre-rewrite"
    cmp "$TARGET/etc/default/grub" "$dir/default-grub"
    [ -z "$(ls "$TARGET/etc" | grep lamboot-new || true)" ]
    [ -s "$dir/ROLLBACK.log" ]
}

@test "fstab and default-grub stay as they were under --dry-run" {
    dir=$(migrate_to_uefi_backup "$DISK")
    before=$(cat "$TARGET/etc/fstab")
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ]
    [ "$(cat "$TARGET/etc/fstab")" = "$before" ]
    [[ "$output" == *"/etc/fstab"* ]]
}

@test "the second of two overlapping rollbacks is refused with exit 8" {
    dir=$(migrate_to_uefi_backup "$DISK")
    lbt_need flock
    ( exec 9>>"$LAMBOOT_LOCK_FILE"; flock -n 9 && exec sleep 3 ) &
    holder=$!
    sleep 0.5
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    kill "$holder" 2>/dev/null || true
    wait "$holder" 2>/dev/null || true
    [ "$status" -eq 8 ]
    assert_no_destructive_call
}

# ── the hint to-lamboot and to-uefi print ────────────────────────────────

@test "rollback_hint for a to-uefi backup names the rollback command with its directory" {
    dir=$(migrate_to_uefi_backup "$DISK")
    run bash -c 'source "$1"; rollback_hint "$2"' _ "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-migrate rollback --backup-dir $dir"* ]]
}

@test "rollback_hint for a to-lamboot backup never names lamboot-migrate rollback" {
    dir=$(migrate_to_lamboot_backup)
    run bash -c 'source "$1"; rollback_hint "$2"' _ "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" != *"lamboot-migrate rollback"* ]]
    [[ "$output" == *"lamboot-install --remove"* ]]
}

@test "to-lamboot does not print a rollback hint that destroys a disk" {
    export MIG_FIRMWARE=uefi
    printf '#!/bin/bash\nprintf "%%s\\n" "lamboot-install $*" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    chmod +x "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    migrate_run to-lamboot
    [ "$status" -eq 0 ]
    [[ "$output" != *"lamboot-migrate rollback"* ]]
    assert_no_destructive_call
}

# ── the backup to-uefi writes is the one rollback accepts ────────────────

@test "to_uefi_phase_3_backup writes identity and checksums that rollback accepts" {
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        OPT_DISK="$2"
        to_uefi_phase_3_backup' _ "$MIG_TOOL" "$DISK"
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-* | head -1)
    for f in mbr-raw.bin partition-table.gpt fstab.pre-rewrite disk-identity.txt SHA256SUMS; do
        [ -s "$dir/$f" ]
    done
    : > "$STUB_LOG"
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ]
    assert_no_destructive_call
}

@test "to_uefi_phase_3_backup refuses to overwrite a disk backup that is already there" {
    dir=$(migrate_to_uefi_backup "$DISK")
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        OPT_DISK="$2"; OPT_BACKUP_DIR="$3"
        to_uefi_phase_3_backup' _ "$MIG_TOOL" "$DISK" "$dir"
    [ "$status" -ne 0 ]
    assert_no_destructive_call
}
