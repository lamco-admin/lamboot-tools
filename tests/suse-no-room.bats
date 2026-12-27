#!/usr/bin/env bats
# openSUSE's default BIOS layout has swap as the last partition, so no room can
# be taken for the ESP. The refusal offered Method B, which shrinks only an
# ext4 or btrfs last partition, and Method C, which then refused the GPT root
# (converted Leap 16.0 lab guest, 2026-12-26: "0 MB shrinkable from the last
# partition (/dev/sda3, swap)").

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    mkdir -p "$LAMBOOT_ETC_ROOT/etc"
    printf 'UUID=a881d2f1-7e2b-4a27-acbc-96bde0239f2b  swap  swap  defaults  0 0\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
}

# refusal FSTYPE SWAP_SECTORS
refusal() {
    run bash -c 'source "$1"
        OPT_DISK=/dev/sda OPT_METHOD=a
        start=$((188743646 - $3 + 1))
        blockdev() { echo 188743680; }
        partition_rows() { printf "Number\n1 2048 18431 8.0 MiB EF02\n2 18432 $((start - 1)) 88.0 GiB 8300\n3 $start 188743646 2.0 GiB 8200\n"; }
        partition_name() { printf -v "$3" "%s%s" "$1" "$2"; }
        blkid() { echo "$2" >/dev/null; case " $* " in *" TYPE "*) echo "$FS" ;; *" UUID "*) echo a881d2f1-7e2b-4a27-acbc-96bde0239f2b ;; esac; }
        disk_lsblk_field() { echo "$PT"; }
        FS=$2 PT=${PT:-gpt}
        guard_disk_free_space /dev/sda 512' _ "$MIG_TOOL" "$1" "$2" </dev/null
}

@test "with swap last the refusal names Method C and the commands that free the swap" {
    refusal swap 4194304
    [ "$status" -eq 4 ]
    [[ "$output" != *"--method B"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"to-uefi --method C --esp-disk DEVICE"* ]]
    [[ "$output" == *"sudo swapoff /dev/sda3"* ]]
    [[ "$output" == *"sudo sed -i.before-esp '\\|^UUID=a881d2f1-7e2b-4a27-acbc-96bde0239f2b[[:space:]]|d' /etc/fstab"* ]]
    [[ "$output" == *"sudo sgdisk -d 3 /dev/sda"* ]]
    [[ "$output" == *"resume="* ]]
}

@test "a swap bigger than the ESP can be made smaller instead, keeping its UUID" {
    refusal swap 4194304
    [[ "$output" == *"sudo sgdisk -d 3 -n 3:184549343:187563998 -t 3:8200 /dev/sda"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"sudo mkswap -U a881d2f1-7e2b-4a27-acbc-96bde0239f2b /dev/sda3"* ]]
}

@test "a swap too small to give the room is only removed" {
    refusal swap 1048576
    [[ "$output" == *"sudo sgdisk -d 3 /dev/sda"* ]]
    [[ "$output" != *"mkswap"* ]]
}

@test "on an MBR disk the commands use sfdisk, which leaves it MBR" {
    PT=dos refusal swap 4194304
    [[ "$output" == *"sudo sfdisk --force --no-reread --delete /dev/sda 3"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"sgdisk -d"* ]]
}

@test "a last partition of another kind isn't offered Method B either" {
    refusal xfs 4194304
    [[ "$output" != *"--method B"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"--method C"* ]]
}

@test "--disk and --esp-disk naming two disks says what to type" {
    run bash -c 'source "$1"; parse_args to-uefi --method C --disk /dev/sda --esp-disk /dev/sdb' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"to-uefi --method C --esp-disk /dev/sdb"* ]] || { echo "$output" >&2; return 1; }
}
