#!/usr/bin/env bats
# lamboot-migrate names partitions the way the kernel does (T1-03): the old
# name guessing turned /dev/nbd1 partition 1 into /dev/nbd11, a different
# disk, and then formatted it.

load fixtures/small/migrate-harness/helpers

SG_HEADER='Number  Start (sector)    End (sector)  Size       Code  Name'
SG_ESP='   1            2048         1128447   550.0 MiB   EF00  EFI System'

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    # nbd1 is the target. nbd11 is another disk that exists at the same time.
    for n in nbd1 nbd1p1 nbd11 nbd0 md0 md0p1 zd0 zd0p1 sda sda1 ata-X ata-X-part1; do : > "$D/$n"; done
}

phase5() {
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        OPT_DISK="$2"; OPT_ESP_SIZE_MB=550; OPT_BACKUP_DIR="$3"
        to_uefi_phase_5_create_esp
        printf "ESP=%s\n" "$LAMBOOT_PHASE5_ESP_DEV"' _ "$MIG_TOOL" "$1" "$BATS_TEST_TMPDIR" </dev/null
}

@test "the tool no longer defines its own partition_device_for" {
    run bash -c 'source "$1"; declare -f partition_device_for' _ "$MIG_TOOL"
    [ "$status" -eq 0 ]
    [[ "$output" == *"lsblk"* ]]
    [[ "$output" != *"nvme|mmcblk|loop"* ]]
}

@test "partition 1 of nbd1 is nbd1p1, not nbd11" {
    export STUB_PARTS="$D/nbd1\n$D/nbd1p1 1"
    run bash -c 'source "$1"; partition_device_for "$2" 1' _ "$MIG_TOOL" "$D/nbd1"
    [ "$status" -eq 0 ]
    [ "$output" = "$D/nbd1p1" ]
}

@test "md, zd and by-id names come from the kernel's answer" {
    export STUB_PARTS="$D/md0\n$D/md0p1 1"
    run bash -c 'source "$1"; partition_device_for "$2" 1' _ "$MIG_TOOL" "$D/md0"
    [ "$output" = "$D/md0p1" ]
    export STUB_PARTS="$D/zd0\n$D/zd0p1 1"
    run bash -c 'source "$1"; partition_device_for "$2" 1' _ "$MIG_TOOL" "$D/zd0"
    [ "$output" = "$D/zd0p1" ]
    export STUB_PARTS="$D/ata-X\n$D/ata-X-part1 1"
    run bash -c 'source "$1"; partition_device_for "$2" 1' _ "$MIG_TOOL" "$D/ata-X"
    [ "$output" = "$D/ata-X-part1" ]
}

@test "a partition the kernel doesn't show is an error, never a guess" {
    export STUB_PARTS="$D/sda"
    run bash -c 'source "$1"; partition_device_for "$2" 1' _ "$MIG_TOOL" "$D/sda"
    [ "$status" -ne 0 ]
    [ -z "$output" ]
}

@test "Phase 5 formats the kernel's partition of nbd1 and never nbd11" {
    export STUB_SGDISK_OUT="$SG_HEADER"
    export STUB_SGDISK_OUT2="$SG_HEADER\n$SG_ESP"
    export STUB_PARTS="$D/nbd1\n$D/nbd1p1 1"
    phase5 "$D/nbd1"
    [ "$status" -eq 0 ]
    [[ "$output" == *"ESP=$D/nbd1p1"* ]]
    grep -q "^mkfs.vfat -F 32 -n ESP $D/nbd1p1\$" "$STUB_LOG"
    ! grep -q "nbd11" "$STUB_LOG"
}

@test "Phase 5 refuses to format when the kernel doesn't show the new partition" {
    export STUB_SGDISK_OUT="$SG_HEADER"
    export STUB_SGDISK_OUT2="$SG_HEADER\n$SG_ESP"
    export STUB_PARTS="$D/nbd1"
    phase5 "$D/nbd1"
    [ "$status" -eq 1 ]
    [[ "$output" == *"doesn't show partition 1"* ]]
    ! grep -q '^mkfs' "$STUB_LOG"
    ! grep -q "nbd11" "$STUB_LOG"
}

@test "Phase 5 asks the kernel again after partprobe, in that order" {
    export STUB_SGDISK_OUT="$SG_HEADER"
    export STUB_SGDISK_OUT2="$SG_HEADER\n$SG_ESP"
    export STUB_PARTS="$D/nbd1\n$D/nbd1p1 1"
    phase5 "$D/nbd1"
    [ "$status" -eq 0 ]
    pp=$(grep -n '^partprobe' "$STUB_LOG" | head -1 | cut -d: -f1)
    mk=$(grep -n '^mkfs.vfat' "$STUB_LOG" | head -1 | cut -d: -f1)
    [ -n "$pp" ] && [ -n "$mk" ] && [ "$pp" -lt "$mk" ]
}

@test "Phase 5 under --dry-run prints a placeholder name and runs nothing" {
    export STUB_SGDISK_OUT="$SG_HEADER"
    export STUB_PARTS="$D/nbd1"
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        LAMBOOT_DRY_RUN=1; OPT_DISK="$2"; OPT_ESP_SIZE_MB=550
        to_uefi_phase_5_create_esp' _ "$MIG_TOOL" "$D/nbd1" </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"<partition "* ]]
    assert_no_destructive_call
    ! grep -q '^mkfs' "$STUB_LOG"
}

# A stock Debian has no partprobe (parted), and sgdisk can't have a disk with a
# mounted partition read again: only partx makes the new partition appear.
@test "Phase 5 finds its new partition where partprobe is missing" {
    export STUB_SGDISK_OUT="$SG_HEADER"
    export STUB_SGDISK_OUT2="$SG_HEADER\n$SG_ESP"
    export STUB_PARTS="$D/nbd1"
    export PARTS_AFTER="$D/nbd1\n$D/nbd1p1 1" PARTS_STATE="$BATS_TEST_TMPDIR/parts"
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        # What the shell does when the program is not installed.
        partprobe() { return 127; }
        partx() { [[ "$1" != -u ]] || : > "$PARTS_STATE"; }
        eval "real_$(declare -f disk_partitions)"
        disk_partitions() {
            [[ ! -e "$PARTS_STATE" ]] || export STUB_PARTS="$PARTS_AFTER"
            real_disk_partitions "$@"
        }
        OPT_DISK="$2"; OPT_ESP_SIZE_MB=550; OPT_BACKUP_DIR="$3"
        to_uefi_phase_5_create_esp' _ "$MIG_TOOL" "$D/nbd1" "$BATS_TEST_TMPDIR" </dev/null
    [ "$status" -eq 0 ]
    grep -q "^mkfs.vfat -F 32 -n ESP $D/nbd1p1\$" "$STUB_LOG"
}

@test "a system without partx is refused before anything is changed" {
    run bash -c '
        source "$1"
        _have_tool() { [[ "$1" != partx ]]; }
        detect_proxmox_method() { echo A; }
        missing_tools
        tools_install_command partx' _ "$MIG_TOOL"
    [[ "$output" == partx* ]]
    [[ "$output" == *util-linux* ]]
}
