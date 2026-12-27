#!/usr/bin/env bats
# lamboot-migrate guards fail closed: a tool that fails, a size that can't be
# read or a question that can't be answered is a refusal (exit 4) before any
# write, never "assume it's fine" (T1-19 guard, T1-21).

load fixtures/small/migrate-harness/helpers

SG_HEADER='Number  Start (sector)    End (sector)  Size       Code  Name'

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
}

# call FUNCTION ARGS...: run one function of the tool with the fixture overrides.
call() {
    run bash -c '
        source "$1"; shift
        _is_block_device() { [[ -e "$1" ]]; }
        "$@"' _ "$MIG_TOOL" "$@" </dev/null
}

# ── guards that read a disk ──────────────────────────────────────────────

@test "hybrid-MBR guard refuses when sgdisk fails instead of passing" {
    export STUB_RC_sgdisk=4
    call guard_no_hybrid_mbr "$DISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"hybrid MBR can't be ruled out"* ]]
}

@test "hybrid-MBR guard refuses when lsblk fails" {
    export STUB_LSBLK_FAIL=1
    call guard_no_hybrid_mbr "$DISK"
    [ "$status" -eq 4 ]
}

@test "hybrid-MBR guard passes on a plain MBR disk" {
    export STUB_PTTYPE=dos STUB_MBR_OUT='Number  Boot  Start  End  Code'
    call guard_no_hybrid_mbr "$DISK"
    [ "$status" -eq 0 ]
}

@test "hybrid-MBR guard still refuses a real hybrid" {
    export STUB_PTTYPE=gpt STUB_MBR_OUT='MBR partitions:\n  1  *  2048  4095  83\n  2  4096  8191  ee'
    call guard_no_hybrid_mbr "$DISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"hybrid MBR detected"* ]]
}

@test "Windows guard refuses when lsblk fails" {
    export STUB_LSBLK_FAIL=1
    call guard_no_windows "$DISK"
    [ "$status" -eq 4 ]
}

@test "Windows guard refuses when sfdisk fails on a disk that has a partition table" {
    export STUB_RC_sfdisk=1 STUB_PTTYPE=dos STUB_LSBLK_OUT=''
    call guard_no_windows "$DISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"Windows-typed partition can't be ruled out"* ]]
}

@test "Windows guard passes on a disk with no partition table at all" {
    export STUB_RC_sfdisk=1 STUB_PTTYPE='' STUB_LSBLK_OUT=''
    call guard_no_windows "$DISK"
    [ "$status" -eq 0 ]
}

# ── free space ───────────────────────────────────────────────────────────

@test "free-space guard refuses when the disk size can't be read" {
    export STUB_BLOCKDEV_FAIL=1 STUB_SGDISK_OUT="$SG_HEADER"
    call guard_disk_free_space "$DISK" 550
    [ "$status" -eq 4 ]
    [[ "$output" == *"can't read the size"* ]]
}

@test "free-space guard refuses when sgdisk -p fails" {
    export STUB_RC_sgdisk=2
    call guard_disk_free_space "$DISK" 550
    [ "$status" -eq 4 ]
}

@test "free-space guard uses the highest end sector, not the last row" {
    # Partition 2 is first on the disk; partition 1 is last and ends near the end.
    export STUB_BLOCKDEV_SZ=20971520 STUB_FSTYPE=xfs
    export STUB_SGDISK_OUT="$SG_HEADER\n   1         1000001        20900000   9.9 GiB     8300  data\n   2            2048         1000000   488.3 MiB   8300  boot"
    export STUB_PARTS="$DISK\n${DISK}1 1\n${DISK}2 2"
    call guard_disk_free_space "$DISK" 550
    [ "$status" -eq 4 ]
    [[ "$output" == *"insufficient free space"* ]]
}

@test "--force doesn't continue past insufficient space" {
    export STUB_BLOCKDEV_SZ=20971520 STUB_FSTYPE=xfs LAMBOOT_FORCE_TEST=1
    export STUB_SGDISK_OUT="$SG_HEADER\n   1            2048        20900000   9.9 GiB     8300  data"
    export STUB_PARTS="$DISK\n${DISK}1 1"
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        LAMBOOT_FORCE=1
        guard_disk_free_space "$2" 550' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$status" -eq 4 ]
}

@test "free-space guard passes with room at the end" {
    export STUB_BLOCKDEV_SZ=20971520
    export STUB_SGDISK_OUT="$SG_HEADER\n   1            2048         4196351   2.0 GiB     8300  data"
    call guard_disk_free_space "$DISK" 550
    [ "$status" -eq 0 ]
}

# ── --esp-size ───────────────────────────────────────────────────────────

@test "--esp-size abc is a usage error" {
    call validate_esp_size abc
    [ "$status" -eq 1 ]
    [[ "$output" == *"needs a number"* ]]
}

@test "--esp-size outside 64 to 4096 is refused with exit 4" {
    for v in 0 1 63 4097 99999; do
        call validate_esp_size "$v"
        [ "$status" -eq 4 ]
    done
}

@test "--esp-size 64, 550 and 4096 are accepted" {
    for v in 64 550 4096; do
        call validate_esp_size "$v"
        [ "$status" -eq 0 ]
    done
}

@test "an existing-ESP check that can't run refuses before Phase 5 could create a second ESP" {
    export STUB_RC_sgdisk=2
    call guard_existing_esp_collision "$DISK"
    [ "$status" -eq 4 ]
}


@test "guard_required_tools no longer asks for rsync, which nothing uses" {
    run bash -c 'source "$1"; declare -f guard_required_tools' _ "$MIG_TOOL"
    [[ "$output" != *"rsync"* ]]
}
