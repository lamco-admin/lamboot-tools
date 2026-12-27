#!/usr/bin/env bats
# A rollback grows the filesystem the run shrank, once its partition has the
# old size again.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

setup() {
    mc_setup
    mkdir -p "$BATS_TEST_TMPDIR/own" "$BATS_TEST_TMPDIR/bk"
    export CALLS="$BATS_TEST_TMPDIR/calls" SIZE=19000000000 MNT=""
    : > "$CALLS"
    local c
    for c in partprobe partx mount umount btrfs e2fsck resize2fs; do
        printf '#!/bin/bash\necho "%s $*" >> "$CALLS"\n' "$c" > "$BATS_TEST_TMPDIR/own/$c"
    done
    printf '#!/bin/bash\necho "$SIZE"\n' > "$BATS_TEST_TMPDIR/own/blockdev"
    printf '#!/bin/bash\n[ -n "$MNT" ] && echo "$MNT"\n' > "$BATS_TEST_TMPDIR/own/findmnt"
    chmod +x "$BATS_TEST_TMPDIR"/own/*
    PATH="$BATS_TEST_TMPDIR/own:$PATH"
}

grow() {   # grow FSTYPE
    printf 'partition 2\nfstype %s\nbytes 19000000000\n' "$1" > "$BATS_TEST_TMPDIR/bk/shrunk.txt"
    run bash -c 'source "$1"; partition_device_for() { printf %s "$1$2"; }; rollback_grow_filesystem "$2" /dev/sda' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/bk" </dev/null
}

@test "an unmounted btrfs filesystem is mounted, grown to max and unmounted" {
    grow btrfs
    [ "$status" -eq 0 ]
    grep -q '^mount -t btrfs -o skip_balance /dev/sda2 ' "$CALLS"
    grep -q '^btrfs filesystem resize 1:max ' "$CALLS"
    grep -q '^umount ' "$CALLS"
}

@test "an unmounted ext4 filesystem is checked and grown" {
    grow ext4
    grep -q '^e2fsck -fy /dev/sda2' "$CALLS"
    grep -q '^resize2fs /dev/sda2' "$CALLS"
}

@test "nothing is grown while the partition is still the small one, and the command is printed" {
    SIZE=18000000000
    grow btrfs
    [ "$status" -eq 0 ]
    run ! grep -q resize "$CALLS"
    printf 'partition 2\nfstype ext4\nbytes 19000000000\n' > "$BATS_TEST_TMPDIR/bk/shrunk.txt"
    grow ext4
    [[ "$output" == *"still shrunk"*"sudo e2fsck -f /dev/sda2 && resize2fs /dev/sda2"* ]]
}

@test "a mounted ext4 filesystem is grown without e2fsck" {
    MNT=/
    grow ext4
    grep -q '^resize2fs /dev/sda2' "$CALLS"
    run ! grep -q e2fsck "$CALLS"
}

@test "a run that shrank nothing has nothing to grow" {
    run bash -c 'source "$1"; partition_device_for() { printf %s "$1$2"; }; rollback_grow_filesystem "$2" /dev/sda' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/bk" </dev/null
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
}

@test "the shrink is recorded once, with the partition's old size" {
    run bash -c 'source "$1"; LAMBOOT_SHRINK_FSTYPE=btrfs; record_shrink "$2" 2 /dev/sda2
        SIZE=1 record_shrink "$2" 2 /dev/sda2; cat "$2/shrunk.txt"' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/bk" </dev/null
    [ "$output" = "partition 2
fstype btrfs
bytes 19000000000" ]
}

@test "rollback grows after the system is unmounted again" {
    run bash -c 'source "$1"; declare -f do_rollback | grep -A1 "rollback_unmount_system;"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"rollback_grow_filesystem"* ]]
}

@test "partitions the restored table lacks are unmounted and dropped before the resize" {
    printf '#!/bin/bash\nprintf "%%s\\n" /dev/sda /dev/sda1 /dev/sda2 /dev/sda4\n' > "$BATS_TEST_TMPDIR/own/lsblk"
    printf '#!/bin/bash\nprintf "%%s\\n" "/dev/sda1 : start=2048, size=10" "/dev/sda2 : start=4096, size=10"\n' > "$BATS_TEST_TMPDIR/own/sfdisk"
    printf '#!/bin/bash\ncase "$*" in *--source\ /dev/sda4*) echo /boot/efi ;; esac\n' > "$BATS_TEST_TMPDIR/own/findmnt"
    chmod +x "$BATS_TEST_TMPDIR"/own/*
    grow ext4
    run grep -E '^(umount|partx)' "$CALLS"
    [ "${lines[0]}" = "umount /boot/efi" ]
    [ "${lines[1]}" = "partx -d --nr 4 /dev/sda" ]
    [ "${lines[2]}" = "partx -u --nr 2 /dev/sda" ]
}
