#!/usr/bin/env bats
# Rolling back a disk that was GPT before the conversion: both copies of the
# table come back. A real sgdisk on an image file.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    # sgdisk, sfdisk and partx live in the sbin directories.
    export PATH="$PATH:/usr/sbin:/sbin"
    rm "$BATS_TEST_TMPDIR/stubs/sgdisk"
    command -v sgdisk >/dev/null || skip "sgdisk isn't installed"
    DISK="$BATS_TEST_TMPDIR/dev/vdb"
    truncate -s 32M "$DISK"
    sgdisk -n 1:2048:+4M -t 1:8300 -n 2:0:+8M -t 2:8300 "$DISK" >/dev/null
    export STUB_DISK_SIZE=33554432 STUB_DISK_SERIAL=serial1 STUB_PTTYPE=gpt
    export STUB_ROOT_SOURCE="$DISK" STUB_BACKING_DISKS="$DISK"
    dir=$(migrate_to_uefi_backup "$DISK")
    sgdisk "--backup=$dir/partition-table.gpt" "$DISK" >/dev/null
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt fstab.pre-rewrite default-grub disk-identity.txt > SHA256SUMS)
    cp "$DISK" "$BATS_TEST_TMPDIR/original.img"
    # The conversion adds an ESP, which changes both copies of the table.
    sgdisk -n 3:0:+4M -t 3:ef00 "$DISK" >/dev/null
}

@test "rollback of an originally GPT disk restores both copies of the table" {
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
    cmp "$DISK" "$BATS_TEST_TMPDIR/original.img"
    sgdisk -v "$DISK" | grep -q 'No problems found'
}

@test "the automatic restore of an originally GPT disk restores both copies of the table" {
    run bash -c 'set -e; source "$1"; OPT_BACKUP_DIR="$2" OPT_DISK="$3"; restore_disk_start "$2" "$3"' _ "$MIG_TOOL" "$dir" "$DISK"
    [ "$status" -eq 0 ]
    cmp "$DISK" "$BATS_TEST_TMPDIR/original.img"
}
