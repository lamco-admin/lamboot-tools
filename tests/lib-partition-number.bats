#!/usr/bin/env bats
# Right after a table write lsblk can list a partition with an empty PARTN, or
# not list it at all for a moment.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

setup() {
    mc_setup
    mkdir -p "$BATS_TEST_TMPDIR/own" "$BATS_TEST_TMPDIR/root"
    export LAMBOOT_ETC_ROOT="$BATS_TEST_TMPDIR/root" SEEN="$BATS_TEST_TMPDIR/seen"
    DISK="$BATS_TEST_TMPDIR/disk"; : > "$DISK"
    printf '#!/bin/bash\nexit 0\n' > "$BATS_TEST_TMPDIR/own/udevadm"
    chmod +x "$BATS_TEST_TMPDIR/own/udevadm"
    PATH="$BATS_TEST_TMPDIR/own:$PATH"
}

lsblk_prints() {   # lsblk_prints BODY
    printf '#!/bin/bash\n%s\n' "$1" > "$BATS_TEST_TMPDIR/own/lsblk"
    chmod +x "$BATS_TEST_TMPDIR/own/lsblk"
}

kernel_numbers() {   # kernel_numbers NAME NUMBER
    mkdir -p "$LAMBOOT_ETC_ROOT/sys/class/block/$1"
    echo "$2" > "$LAMBOOT_ETC_ROOT/sys/class/block/$1/partition"
}

ask() { run bash -c 'source "$1"; partition_device_for "$2" 3' _ "$MIG_TOOL" "$DISK" </dev/null; }

@test "names listed with empty numbers are numbered by the kernel" {
    lsblk_prints 'printf "%s\n" "/dev/sda " "/dev/sda1 " "/dev/sda3 "'
    kernel_numbers sda1 1
    kernel_numbers sda3 3
    ask
    [ "$output" = /dev/sda3 ]
}

@test "a partition that isn't listed yet is asked for again" {
    lsblk_prints 'if [ -e "$SEEN" ]; then echo "/dev/sda3 3"; else : > "$SEEN"; echo "/dev/sda "; fi'
    ask
    [ "$output" = /dev/sda3 ]
}

@test "a partition that never appears is refused, with no name guessed" {
    lsblk_prints 'printf "%s\n" "/dev/sda " "/dev/sda1 1"'
    ask
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

# util-linux before 2.39 (Debian 12, Ubuntu 22.04, RHEL 9) has no PARTN column,
# and lsblk then prints nothing on stdout and exits 1.
OLD_LSBLK='case "$*" in *PARTN*) echo "lsblk: unknown column: PARTN" >&2; exit 1 ;; esac
printf "%s\n" /dev/sda /dev/sda1 /dev/sda3'

@test "an lsblk without the PARTN column still gives every partition and its number" {
    lsblk_prints "$OLD_LSBLK"
    kernel_numbers sda1 1
    kernel_numbers sda3 3
    ask
    [ "$output" = /dev/sda3 ]
    run bash -c 'source "$1"; disk_partitions "$2"' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$output" = $'/dev/sda1 1\n/dev/sda3 3' ]
}

@test "partition_number takes the kernel's number, asks lsblk only without one, and fails without either" {
    lsblk_prints "$OLD_LSBLK"
    kernel_numbers sda3 3
    run bash -c 'source "$1"; partition_number /dev/sda3' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]; [ "$output" = 3 ]
    run bash -c 'source "$1"; partition_number /dev/sda9' _ "$MIG_TOOL" </dev/null
    [ "$status" -ne 0 ]; [ -z "$output" ]
    lsblk_prints 'echo 9'
    run bash -c 'source "$1"; partition_number /dev/sda9' _ "$MIG_TOOL" </dev/null
    [ "$output" = 9 ]
}

@test "no shell tool asks lsblk for PARTN itself" {
    cd "$BATS_TEST_DIRNAME/.."
    # lib/lamboot-toolkit-lib.sh has the two functions that may.
    run grep -nE '^[^#]*lsblk[^#]*PARTN' tools/lamboot-repair tools/lamboot-migrate tools/lamboot-diagnose tools/lamboot-esp tools/lamboot-doctor tools/lamboot-uki-build tools/lamboot-backup lib/lamboot-grub-removal.sh
    [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "a stopped conversion names the stage to resume with" {
    local d="$BATS_TEST_TMPDIR/bk"
    mkdir -p "$d"
    : > "$d/phase-3.done"; : > "$d/phase-3b.done"; : > "$d/phase-4.done"
    run bash -c 'source "$1"; OPT_BACKUP_DIR="$2"; migrate_resume_command' _ "$MIG_TOOL" "$d" </dev/null
    [ "$output" = "sudo lamboot-migrate to-uefi --stage esp --backup-dir $d" ]
}

@test "a rollback finds the ESP in the disk's table when lsblk has no types yet" {
    local d="$BATS_TEST_TMPDIR/bk"
    mkdir -p "$d"; echo x > "$d/esp-added.txt"
    lsblk_prints 'case " $* " in *PARTTYPE*) echo "/dev/sda2 " ;; *) echo "/dev/sda2 2" ;; esac'
    run bash -c 'source "$1"; ROLLBACK_SYSTEM=target ROLLBACK_DISK="$3"
        sgdisk_esp_partnum() { printf 2; }; lamboot_run() { echo "run $*"; }
        rollback_mount_esp "$2"' _ "$MIG_TOOL" "$d" "$DISK" </dev/null
    [[ "$output" == *"run mount /dev/sda2 "* ]]
}
