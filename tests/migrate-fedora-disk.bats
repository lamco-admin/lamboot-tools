#!/usr/bin/env bats
# Fedora's layouts: a btrfs subvolume root, the missing-programs report, and
# what Method B leaves mounted.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

setup() {
    mc_setup
    mkdir -p "$BATS_TEST_TMPDIR/own"
    PATH="$BATS_TEST_TMPDIR/own:$PATH"
}

in_migrate() {   # in_migrate SCRIPT [ARGS...]: source the tool and run SCRIPT
    local s="$1"; shift
    run bash -c 'source "$1"; _is_block_device() { [[ -e "$1" ]]; }; shift; '"$s" _ "$MIG_TOOL" "$@" </dev/null
}

@test "a root on a btrfs subvolume names its disk" {
    export STUB_ROOT_SOURCE="$ROOTPART[/root]"
    in_migrate 'detect_target_disk'
    [ "$status" -eq 0 ]
    [ "$output" = "$ROOTDISK" ]
}

@test "a btrfs root on several disks is refused with the reason" {
    export STUB_ROOT_SOURCE="$ROOTPART[/root]" STUB_BACKING_DISKS="$ROOTDISK $VDB"
    in_migrate 'detect_target_disk'
    [ "$status" -eq 1 ]
    in_migrate 'target_disk_reason'
    [[ "$output" == *"$ROOTPART spans several disks"* ]]
}

@test "Method A refuses the live medium's own disk" {
    in_migrate 'disk_backs_path() { return 0; }; mount_disks() { return 1; }; OPT_DISK="$1"; guard_disk_matches_method A' "$ROOTDISK"
    [ "$status" -eq 4 ]
    [[ "$output" == *"live system"* ]]
}

@test "the install command names the packages of this system's manager" {
    printf 'ID=fedora\n' > "$BATS_TEST_TMPDIR/os-release"
    export ESP_SNAPSHOT_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    in_migrate 'tools_install_command sgdisk efibootmgr mkfs.vfat'
    [ "$output" = "sudo dnf install gdisk efibootmgr dosfstools" ]
}

@test "on Enterprise Linux 10 the command for gdisk enables EPEL first, elsewhere it doesn't" {
    export ESP_SNAPSHOT_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    local epel="sudo dnf install https://dl.fedoraproject.org/pub/epel/epel-release-latest-10.noarch.rpm && "
    printf 'ID="almalinux"\nID_LIKE="rhel centos fedora"\nVERSION_ID="10.3"\n' > "$ESP_SNAPSHOT_OS_RELEASE"
    in_migrate 'tools_install_command sgdisk efibootmgr'
    [ "$output" = "${epel}sudo dnf install gdisk efibootmgr" ] || { echo "$output" >&2; return 1; }
    in_migrate 'tools_install_command efibootmgr'
    [ "$output" = "sudo dnf install efibootmgr" ]
    printf 'ID="centos"\nID_LIKE="rhel fedora"\nVERSION_ID="10"\n' > "$ESP_SNAPSHOT_OS_RELEASE"
    in_migrate 'tools_install_command sgdisk'
    [ "$output" = "${epel}sudo dnf install gdisk" ]
    printf 'ID="almalinux"\nID_LIKE="rhel centos fedora"\nVERSION_ID="9.9"\n' > "$ESP_SNAPSHOT_OS_RELEASE"
    in_migrate 'tools_install_command sgdisk'
    [ "$output" = "sudo dnf install gdisk" ]
}

@test "without sgdisk the partition table is still read" {
    printf '%s\n' 'label: dos' 'device: /dev/sda' 'unit: sectors' '' \
        '/dev/sda1 : start=        2048, size=     4194304, type=83, bootable' \
        '/dev/sda2 : start=     4196352, size=    37746688, type=ef' > "$BATS_TEST_TMPDIR/own/dump"
    printf '#!/bin/bash\ncat "%s"\n' "$BATS_TEST_TMPDIR/own/dump" > "$BATS_TEST_TMPDIR/own/sfdisk"
    chmod +x "$BATS_TEST_TMPDIR/own/sfdisk"
    in_migrate '_have_tool() { [[ "$1" != sgdisk ]]; }; partition_rows /dev/sda'
    [ "${lines[0]}" = "1 2048 4196351 2048 MiB 83" ]
    [ "${lines[1]}" = "2 4196352 41943039 18431 MiB EF00" ]
}

@test "preflight checks the room when only sgdisk and efibootmgr are missing" {
    in_migrate '
        MIGRATE_PREFLIGHT=1 MIGRATE_PREFLIGHT_STOP=7
        missing_tools() { printf "%s\n" sgdisk efibootmgr; }
        _have_tool() { true; }
        phase1_resolve_disk() { OPT_DISK=/dev/sda; }
        guard_disk_matches_method() { :; }
        phase1_space_or_existing_esp() { emit_finding migrate.test.room preflight info pass room room "{}" "{}"; }
        preflight_room_without_tools A
        echo "stop=$MIGRATE_PREFLIGHT_STOP"
        printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}" "$LAMBOOT_JSON_FINDINGS"'
    [[ "$output" == *"stop=7"* ]]
    [[ "$output" == *"migrate.test.room"* ]]
}

@test "preflight goes no further when a program that reads the disk is missing" {
    in_migrate '
        missing_tools() { printf "%s\n" sgdisk lsblk; }
        _have_tool() { true; }
        preflight_step() { printf "step %s\n" "$1"; }
        preflight_room_without_tools A'
    [ -z "$output" ]
}

@test "Method B's phase 5 mounts nothing: phase 5b does, over the mounted root" {
    export STUB_FSTYPE=vfat
    in_migrate '
        OPT_DISK="$1" OPT_METHOD=B LAMBOOT_NEEDS_SHRINK=0
        LAMBOOT_TARGET_ROOT="$BATS_TEST_TMPDIR/target"
        sgdisk_esp_partnum() { printf 3; }; settle_partitions() { :; }
        partition_name() { printf -v "$3" %s "${1}3"; }
        mark_phase() { :; }
        lamboot_run() { printf "run %s\n" "$*"; }
        to_uefi_phase_5_create_esp' "$VDB"
    [ "$status" -eq 0 ]
    [[ "$output" != *"run mount"* ]]
}

@test "an offline btrfs root gets its filesystem UUID" {
    export STUB_ROOT_SOURCE="/dev/vda3[/root]"
    printf '#!/bin/bash\ncase " $* " in *" /dev/vda3 "*) echo 1111-2222 ;; *) exit 2 ;; esac\n' > "$BATS_TEST_TMPDIR/own/blkid"
    chmod +x "$BATS_TEST_TMPDIR/own/blkid"
    run bash -c '
        source "$1"
        offline_regen_run() { echo "uuid=$5"; }
        LAMBOOT_OFFLINE_ROOT=/mnt/x offline_regen_bls' _ "$BATS_TEST_DIRNAME/../tools/lamboot-repair" </dev/null
    [[ "$output" == *"uuid=1111-2222"* ]]
}

@test "Fedora's grub.cfg, which reads its kernels from the BLS entries, passes the offline check" {
    mkdir -p "$BATS_TEST_TMPDIR/boot/loader/entries"
    printf 'insmod blscfg\nblscfg\nmenuentry "UEFI Firmware Settings" { fwsetup; }\n' > "$BATS_TEST_TMPDIR/grub.cfg"
    in_migrate 'grub_cfg_boots_bls_entries "$1" "$2"' "$BATS_TEST_TMPDIR/grub.cfg" "$BATS_TEST_TMPDIR/boot"
    [ "$status" -ne 0 ]
    printf 'title Fedora\nlinux /vmlinuz-7\n' > "$BATS_TEST_TMPDIR/boot/loader/entries/a.conf"
    in_migrate 'grub_cfg_boots_bls_entries "$1" "$2"' "$BATS_TEST_TMPDIR/grub.cfg" "$BATS_TEST_TMPDIR/boot"
    [ "$status" -eq 0 ]
}

@test "a rollback without sgdisk says so instead of an unreadable identifier" {
    printf 'disk %s\n' "$VDB" > "$BATS_TEST_TMPDIR/disk-identity.txt"
    printf 'ID=fedora\n' > "$BATS_TEST_TMPDIR/os-release"
    export ESP_SNAPSHOT_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    in_migrate '
        _have_tool() { [[ "$1" != sgdisk ]]; }
        disk_identity_compare() { echo "no GPT identifier"; return 1; }
        _rollback_refuse() { echo "$2"; exit 4; }
        OPT_DISK="$1"; rollback_resolve_disk "$BATS_TEST_TMPDIR"' "$VDB"
    [ "$status" -eq 4 ]
    [[ "$output" == *"sudo dnf install gdisk"* ]]
}

@test "the Method B boot entry command installs efibootmgr where the converted system has none" {
    local t="$BATS_TEST_TMPDIR/conv"
    mkdir -p "$t/etc" "$BATS_TEST_TMPDIR/bk"
    printf 'ID=fedora\n' > "$t/etc/os-release"
    in_migrate 'LAMBOOT_TARGET_ROOT="$1" OPT_BACKUP_DIR="$2" OPT_DISK=/dev/sda OPT_BOOTLOADER=grub-efi LAMBOOT_PHASE5_ESP_PARTNUM=3
        migrate_entry_loader() { printf "%s" "\\EFI\\fedora\\shimx64.efi"; }
        target_run() { return 1; }
        migrate_note_deferred_entry; migrate_entry_command "$2" B' "$t" "$BATS_TEST_TMPDIR/bk"
    [[ "$output" == "sudo dnf install efibootmgr && sudo efibootmgr --create --disk /dev/sda --part 3 "* ]]
}

@test "the Method B boot entry command is the plain one where efibootmgr is there" {
    mkdir -p "$BATS_TEST_TMPDIR/bk"
    in_migrate 'LAMBOOT_TARGET_ROOT="$1" OPT_BACKUP_DIR="$1" OPT_DISK=/dev/sda OPT_BOOTLOADER=grub-efi LAMBOOT_PHASE5_ESP_PARTNUM=3
        migrate_entry_loader() { printf x; }
        target_run() { return 0; }
        migrate_note_deferred_entry; migrate_entry_command "$1" B' "$BATS_TEST_TMPDIR/bk"
    [[ "$output" == "sudo efibootmgr --create "* ]]
}
