#!/usr/bin/env bats
# openSUSE's ESP after shim-install calls the shim shim.efi and the signed GRUB
# grub.efi (listing of a converted Leap 16.0, 2026-12-26). `verify` exited 2 on
# it: "\EFI\BOOT\BOOTX64.EFI matches none of the installed loaders (1 compared)
# ... By its content it is: shim". grubx64.efi there is grub-install's own
# image, which nothing starts.

load fixtures/small/repair-harness/helpers
load fixtures/small/migrate-harness/helpers

# suse_esp DIR: the files of the listing, each a small PE.
suse_esp() {
    local e="$1" f
    mkdir -p "$e/EFI/boot" "$e/EFI/opensuse"
    migrate_fake_pe "$e/EFI/opensuse/shim.efi" shim
    migrate_fake_pe "$e/EFI/opensuse/grub.efi" grub-signed
    migrate_fake_pe "$e/EFI/opensuse/grubx64.efi" grub-install
    migrate_fake_pe "$e/EFI/opensuse/MokManager.efi" mok
    printf 'search --fs-uuid\nconfigfile /boot/grub2/grub.cfg\n' > "$e/EFI/opensuse/grub.cfg"
    printf 'shim.efi,openSUSE\n' > "$e/EFI/opensuse/boot.csv"
    mkdir -p "$e/EFI/BOOT"
    cp "$e/EFI/opensuse/shim.efi" "$e/EFI/BOOT/BOOTX64.EFI"
    for f in grub.efi grub.cfg MokManager.efi; do cp "$e/EFI/opensuse/$f" "$e/EFI/BOOT/$f"; done
}

finding_status() {
    printf '%s' "$output" | jq -r --arg id "$1" '[.findings[] | select(.id == $id)][0].status'
}

@test "verify accepts a converted openSUSE: its fallback is shim.efi" {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    suse_esp "$ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/sda3" STUB_BACKING_DISKS=/dev/sda
    : > "$STUB_ROOT_SOURCE"
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P" MIG_NO_TOOLS=sgdisk
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* opensuse-secureboot\tHD(3,GPT,x)/File(\\EFI\\opensuse\\shim.efi)'
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.fallback_identity)" = "pass" ] || { echo "$output" >&2; return 1; }
    [ "$status" -eq 0 ]
}

@test "verify still finds a loader where openSUSE's shim and signed GRUB are the only ones" {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    suse_esp "$ESP"
    rm "$ESP/EFI/opensuse/grubx64.efi"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/sda3" STUB_BACKING_DISKS=/dev/sda
    : > "$STUB_ROOT_SOURCE"
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P" MIG_NO_TOOLS=sgdisk
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.pe32_bootloader)" = "pass" ] || { echo "$output" >&2; return 1; }
}

@test "repair rebuilds a missing openSUSE fallback as shim, with what that shim loads" {
    rh_repair_setup
    rm -rf "$RH_ESP/EFI"
    mkdir -p "$RH_ESP/EFI/opensuse" "$RH_ESP/EFI/BOOT"
    rh_fake_shim "$RH_ESP/EFI/opensuse/shim.efi" SUSE grub.efi
    rh_fake_grub "$RH_ESP/EFI/opensuse/grub.efi" SUSE
    rh_fake_grub "$RH_ESP/EFI/opensuse/grubx64.efi" SUSE-install
    printf 'MM-SUSE\n' > "$RH_ESP/EFI/opensuse/MokManager.efi"
    printf 'configfile /boot/grub2/grub.cfg\n' > "$RH_ESP/EFI/opensuse/grub.cfg"
    printf 'ID="opensuse-leap"\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    rh_repair --auto
    [ "$status" -eq 0 ] || { echo "$output$stderr" >&2; return 1; }
    cmp "$RH_ESP/EFI/BOOT/BOOTX64.EFI" "$RH_ESP/EFI/opensuse/shim.efi"
    cmp "$RH_ESP/EFI/BOOT/grub.efi" "$RH_ESP/EFI/opensuse/grub.efi"
    cmp "$RH_ESP/EFI/BOOT/grub.cfg" "$RH_ESP/EFI/opensuse/grub.cfg"
    cmp "$RH_ESP/EFI/BOOT/MokManager.efi" "$RH_ESP/EFI/opensuse/MokManager.efi"
    [ ! -e "$RH_ESP/EFI/BOOT/grubx64.efi" ]
}

@test "esp inventory lists openSUSE's shim and signed GRUB" {
    rh_setup
    suse_esp "$RH_ESP"
    rh_mount_esp
    run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" inventory --esp "$RH_ESP" --json </dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.inventory.bootloader.shim")] | length >= 1' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "esp.inventory.bootloaders")][0].context.count >= 1' >/dev/null
}

@test "a copy of openSUSE's signed GRUB is identified by its content as grub" {
    rh_setup
    local e="$BATS_TEST_TMPDIR/s"
    mkdir -p "$e/EFI/opensuse"
    printf 'no marker at all\n' > "$e/EFI/opensuse/grub.efi"
    cp "$e/EFI/opensuse/grub.efi" "$e/copy.efi"
    run bash -c 'source "$1"; lamboot_identify_loader "$2" "$3"' _ "$BATS_TEST_DIRNAME/../lib/lamboot-toolkit-lib.sh" "$e/copy.efi" "$e"
    [[ "$output" == grub$'\t'* ]] || { echo "$output" >&2; return 1; }
}
