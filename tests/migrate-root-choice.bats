#!/usr/bin/env bats
# Method B identifies the target's root filesystem from its contents, never from
# its position, and refuses before anything is written when it can't.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers
load fixtures/small/migrate-roots/helpers

setup() { rt_setup; }
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

@test "a root first and a data partition last picks the root" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    rt_preflight
    rt_picked 1
    mc_assert_nothing_written
}

@test "a root on the last partition is picked" {
    rt_data 1; rt_system 2 UUID=BBBB-2222
    rt_preflight
    rt_picked 2
}

@test "an fstab naming the root by its device path is accepted" {
    rt_system 1 /dev/sda1; rt_data 2
    rt_preflight
    rt_picked 1
}

@test "two installed systems are refused with both listed" {
    rt_system 1 UUID=AAAA-1111; rt_system 2 UUID=BBBB-2222
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "${VDB}1"; rt_says "${VDB}2"; rt_says "--root-partition"
    mc_assert_nothing_written
}

@test "a disk with no installed system is refused" {
    rt_data 1; rt_data 2
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "--root-partition"
    mc_assert_nothing_written
}

@test "a system whose fstab names another filesystem for / is refused" {
    rt_system 1 UUID=9999-9999; rt_data 2
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "names UUID=9999-9999"
}

@test "a stale copy beside the real root does not make it ambiguous" {
    rt_system 1 UUID=AAAA-1111; rt_system 2 UUID=AAAA-1111
    rt_preflight
    rt_picked 1
}

@test "--root-partition picks one of two systems" {
    rt_system 1 UUID=AAAA-1111; rt_system 2 UUID=BBBB-2222
    rt_preflight --root-partition "${VDB}2"
    rt_picked 2
}

@test "--root-partition naming a data partition is refused" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    rt_preflight --root-partition "${VDB}2"
    [ "$status" -eq 4 ]
    rt_says "holds no installed system"
}

@test "a root on a logical volume of the disk is refused as LVM" {
    rt_data 1; rt_data 2
    export STUB_LSBLK_OUT="$BATS_TEST_TMPDIR/dev/vg-root lvm ext4"
    : > "$BATS_TEST_TMPDIR/dev/vg-root"
    mkdir -p "$RT_FS/vg-root/etc"
    printf 'ID=debian\n' > "$RT_FS/vg-root/etc/os-release"
    printf '%s / ext4 defaults 0 1\n' "$BATS_TEST_TMPDIR/dev/vg-root" > "$RT_FS/vg-root/etc/fstab"
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "root on LVM"
    mc_assert_nothing_written
}

# checks that used to run after the first write

@test "a /boot that no attached disk holds is refused before anything is written" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    printf 'UUID=CCCC-3333 /boot ext4 defaults 0 2\n' >> "$RT_FS/vdb1/etc/fstab"
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "mounts /boot from a filesystem"
    mc_assert_nothing_written
}

@test "two ESPs are refused" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    export STUB_SGDISK_OUT='Number  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         2000   1.0 MiB   EF00  a\n   2            2001         3000   1.0 MiB   EF00  b'
    rt_preflight
    rt_says "2 EFI System Partitions"
}

@test "an ESP that isn't vfat is refused" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    export STUB_SGDISK_OUT='Number  Start (sector)    End (sector)  Size       Code  Name\n   2            2001         3000   1.0 MiB   EF00  b'
    rt_preflight
    rt_says "not vfat"
}

@test "a target whose root can't be mounted read-only is refused, not taken as checked" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    run bash -c '
        source "$1"
        MIGRATE_ROOT_PARTNUM=""
        guard_target_filesystems B
        echo "went on"
    ' _ "$MIG_TOOL"
    [ "$status" -eq 4 ]
    [[ "$output" == *"couldn't be mounted to read its fstab"* && "$output" != *"went on"* ]]
}

@test "the probe of the target's root sets the caller's variable whatever its name" {
    run bash -c '
        source "$1"
        partition_name() { printf -v "$3" "%s" /dev/vdb1; }
        target_probe_dir() { printf -v "$1" "%s" /probe; }
        device_tag() { echo btrfs; }
        mount() { :; }
        MIGRATE_ROOT_PARTNUM=1
        f() { local dir="" part="" root="" out=""; for v in dir part root out; do bios_probe_target_root "$v"; echo "$v=${!v}"; done; }
        f
    ' _ "$MIG_TOOL"
    [ "$(grep -c "=/probe$" <<<"$output")" -eq 4 ] || { echo "$output" >&2; return 1; }
}
