#!/usr/bin/env bats
# A snapshot taken while a system was converted keeps a fstab that names the
# ESP. Where the boot menu starts snapshots, the conversion writes that line
# with nofail, so such a snapshot still boots once a rollback removed the ESP.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

SG_ESP_TABLE='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1128447   550.0 MiB   EF00  EFI System'
PLAIN=' /boot/efi vfat umask=0077,shortname=winnt 0 1$'
NOFAIL=' /boot/efi vfat umask=0077,shortname=winnt,nofail 0 1$'

setup() {
    mc_setup
    export STUB_SGDISK_OUT="$SG_ESP_TABLE" STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1"
    export STUB_SIZE_vda=3145728 STUB_TYPE_vda1=vfat
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

a_run() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 "${@:4}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$@"; }

# root_is FSTYPE [MENU_SCRIPT]
root_is() {
    printf 'UUID=0a0b0c0d-1111-2222-3333-444455556666 / %s defaults 0 0\n' "$1" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    [[ -z "${2:-}" ]] || { mkdir -p "$LAMBOOT_ETC_ROOT/etc/grub.d"; : > "$LAMBOOT_ETC_ROOT/etc/grub.d/$2"; }
}

@test "btrfs with openSUSE's snapshot menu gets the ESP with nofail, and the plan shows the line" {
    root_is btrfs 80_suse_btrfs_snapshot
    a_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "$NOFAIL" "$LAMBOOT_ETC_ROOT/etc/fstab"
    [[ "$output" == *"/boot/efi vfat umask=0077,shortname=winnt,nofail 0 1"* ]]
}

@test "btrfs with grub-btrfs gets the ESP with nofail" {
    root_is btrfs 41_snapshots-btrfs
    a_run --yes
    grep -q "$NOFAIL" "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "the dry run shows the fstab line with nofail" {
    root_is btrfs 80_suse_btrfs_snapshot
    a_run --dry-run
    [[ "$output" == *"DRY-RUN"*"/boot/efi vfat umask=0077,shortname=winnt,nofail 0 1"* ]]
}

@test "btrfs without a snapshot menu, and ext4 with one, keep the plain line" {
    root_is btrfs
    a_run --yes
    grep -q "$PLAIN" "$LAMBOOT_ETC_ROOT/etc/fstab"
    root_is ext4 80_suse_btrfs_snapshot
    rm -rf "$LAMBOOT_BACKUP_ROOT"/*
    a_run --yes
    grep -q "$PLAIN" "$LAMBOOT_ETC_ROOT/etc/fstab"
}
