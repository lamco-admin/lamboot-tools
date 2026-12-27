#!/usr/bin/env bats
# util-linux 2.32 (RHEL 8) has no PTTYPE column, and lsblk then prints nothing
# on stdout and exits 1.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

setup() {
    mc_setup
    mkdir -p "$BATS_TEST_TMPDIR/own"
    DISK="$BATS_TEST_TMPDIR/disk"; : > "$DISK"
    PATH="$BATS_TEST_TMPDIR/own:$PATH"
    own lsblk 'case "$*" in
        *PTTYPE*) echo "lsblk: unknown column: PTTYPE" >&2; exit 1 ;;
        *absent*) exit 32 ;;
        *) echo disk ;;
    esac'
}

own() {   # own NAME BODY
    printf '#!/bin/bash\n%s\n' "$2" > "$BATS_TEST_TMPDIR/own/$1"
    chmod +x "$BATS_TEST_TMPDIR/own/$1"
}

field() { run bash -c 'source "$1"; disk_lsblk_field "$2" PTTYPE' _ "$MIG_TOOL" "${1:-$DISK}" </dev/null; }

@test "without the PTTYPE column the table type comes from blkid" {
    own blkid 'echo gpt'
    field
    [ "$status" -eq 0 ]; [ "$output" = gpt ]
}

@test "a disk with no table is an empty answer, as lsblk gives it" {
    own blkid 'exit 2'
    field
    [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "a disk that can't be listed and a blkid that fails are still failures" {
    own blkid 'exit 2'
    field /dev/absent
    [ "$status" -eq 1 ]
    own blkid 'exit 4'
    field
    [ "$status" -eq 1 ]
}

# util-linux before 2.37 has no MOUNTPOINTS column either.
old_mounts() {   # old_mounts MOUNTPOINT_OF_PARTITION_1
    own lsblk 'case "$*" in
        *MOUNTPOINTS*) echo "lsblk: unknown column: MOUNTPOINTS" >&2; exit 1 ;;
    esac
    printf "%s\n" "NAME=\"/dev/sdb\" TYPE=\"disk\" FSTYPE=\"\" MOUNTPOINT=\"\"" \
        "NAME=\"/dev/sdb1\" TYPE=\"part\" FSTYPE=\"ext4\" MOUNTPOINT=\"'"$1"'\""'
}

@test "an lsblk without MOUNTPOINTS still says what is mounted from the disk" {
    old_mounts /srv/data
    run bash -c 'source "$1"; carrier_other_mounts /dev/sdb' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]; [ "$output" = /srv/data ]
}
