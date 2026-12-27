#!/usr/bin/env bats
# Device and mount resolution fails closed: "cannot tell" is never "go ahead".

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    DEV="$BATS_TEST_TMPDIR/fakedev"; : > "$DEV"
}

@test "disks_backing prints the disk of a partition" {
    lbt_stub lsblk 'printf "%s\n" "/dev/sda1 part" "/dev/sda disk"'
    run disks_backing "$DEV"
    [ "$output" = "/dev/sda" ]
}

@test "disks_backing prints every disk under an LVM volume" {
    lbt_stub lsblk 'printf "%s\n" "/dev/mapper/vg-root lvm" "/dev/sda2 part" "/dev/sda disk" "/dev/sdb1 part" "/dev/sdb disk"'
    run disks_backing "$DEV"
    [ "${lines[0]}" = "/dev/sda" ]
    [ "${lines[1]}" = "/dev/sdb" ]
}

@test "disks_backing fails with no output when lsblk reports no disk, the device is missing, or lsblk is absent" {
    lbt_stub lsblk 'exit 0'
    run disks_backing "$DEV"
    [ "$status" -eq 1 ]; [ -z "$output" ]
    run disks_backing "$BATS_TEST_TMPDIR/nope"
    [ "$status" -eq 1 ]
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/empty" /bin/bash -c 'source "$1"; disks_backing /dev/null' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
}

@test "find_disk_for_mount prints the disk, never a bare /dev/, for a whole-disk source" {
    lbt_stub findmnt "echo $DEV"
    lbt_stub lsblk 'printf "%s\n" "/dev/sdb disk"'
    run find_disk_for_mount /x
    [ "$status" -eq 0 ]
    [ "$output" = "/dev/sdb" ]
}

@test "find_disk_for_mount fails when the source cannot be found" {
    lbt_stub findmnt 'exit 1'
    run find_disk_for_mount /x
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "disk_backs_path: 0 when the disk backs the path, 1 when not, 2 when unknown" {
    lbt_stub findmnt "echo $DEV"
    lbt_stub lsblk 'printf "%s\n" "/dev/sda1 part" "/dev/sda disk"'
    run disk_backs_path /dev/sda /
    [ "$status" -eq 0 ]
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 1 ]
    lbt_stub findmnt 'exit 1'
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 2 ]
    run disk_backs_path "" /
    [ "$status" -eq 2 ]
}

@test "partition_device_for reads the kernel name: nbd1 partition 1 is nbd1p1, never nbd11" {
    lbt_stub lsblk 'printf "%s\n" "/dev/nbd1 " "/dev/nbd1p1 1" "/dev/nbd1p2 2"'
    run partition_device_for "$DEV" 1
    [ "$output" = "/dev/nbd1p1" ]
    run partition_device_for "$DEV" 2
    [ "$output" = "/dev/nbd1p2" ]
}

@test "partition_device_for fails with no output for a partition that is not visible or a bad number" {
    lbt_stub lsblk 'printf "%s\n" "/dev/sda " "/dev/sda1 1"'
    run partition_device_for "$DEV" 5
    [ "$status" -eq 1 ]; [ -z "$output" ]
    run partition_device_for "$DEV" "1;x"
    [ "$status" -eq 1 ]
    run partition_device_for "$BATS_TEST_TMPDIR/nope" 1
    [ "$status" -eq 1 ]
}

@test "path_is_mounted: 0 for a mount point, 1 for a plain directory, 2 without findmnt" {
    run path_is_mounted /proc
    [ "$status" -eq 0 ]
    run path_is_mounted "$BATS_TEST_TMPDIR"
    [ "$status" -eq 1 ]
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/empty" /bin/bash -c 'source "$1"; path_is_mounted /proc' _ "$LBT_LIB"
    [ "$status" -eq 2 ]
}
