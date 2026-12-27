#!/usr/bin/env bats
# openSUSE's package scripts and update-bootloader act on LOADER_TYPE in
# /etc/sysconfig/bootloader. A conversion that left "grub2" there never updated
# the ESP again: after reinstalling shim and grub2-x86_64-efi, pbl.log showed
# only grub2-install --target=i386-pc (converted Leap 16.0, 2026-12-26).

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    F="$LAMBOOT_ETC_ROOT/etc/sysconfig/bootloader"
    mkdir -p "${F%/*}"
    # As the installed guest had it.
    printf '## Type: list\nLOADER_TYPE="grub2"\n\nSECURE_BOOT="yes"\nTRUSTED_BOOT="no"\n' > "$F"
    d="$LAMBOOT_ETC_ROOT/boot/efi/EFI/opensuse"
    mkdir -p "$d"
    for f in shim.efi grub.efi grub.cfg; do echo configfile > "$d/$f"; done
    mkdir -p "$BATS_TEST_TMPDIR/ok"
    for f in rpm zypper shim-install grub2-mkconfig; do
        printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/ok/$f"; chmod +x "$BATS_TEST_TMPDIR/ok/$f"
    done
    export PATH="$BATS_TEST_TMPDIR/ok:$PATH"
}

zypper_step() { run bash -c 'source "$1"; grub_bootloader_id() { printf opensuse; }; install_grub_zypper /boot/efi' _ "$MIG_TOOL" </dev/null; }

@test "the conversion sets LOADER_TYPE=grub2-efi and Secure Boot, and says what stays with BIOS" {
    sed -i 's/SECURE_BOOT="yes"/SECURE_BOOT="no"/' "$F"
    zypper_step
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -qx 'LOADER_TYPE="grub2-efi"' "$F"
    grep -qx 'SECURE_BOOT="yes"' "$F"
    grep -qx 'TRUSTED_BOOT="no"' "$F"
    grep -qx '## Type: list' "$F"
    [[ "$output" == *"a BIOS boot starts"* ]]
}

@test "a LOADER_TYPE that isn't grub2 is left as it is" {
    sed -i 's/LOADER_TYPE="grub2"/LOADER_TYPE="none"/' "$F"
    zypper_step
    [ "$status" -eq 0 ]
    grep -qx 'LOADER_TYPE="none"' "$F"
    [[ "$output" == *"LOADER_TYPE"* ]]
}

@test "a dry run leaves the file alone" {
    cp "$F" "$BATS_TEST_TMPDIR/before"
    run bash -c 'source "$1"; LAMBOOT_DRY_RUN=1; grub_bootloader_id() { printf opensuse; }; install_grub_zypper /boot/efi' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]
    cmp "$F" "$BATS_TEST_TMPDIR/before"
}

@test "the backup keeps the file and rollback puts it back" {
    B="$BATS_TEST_TMPDIR/backup"; mkdir -p "$B"
    cp "$F" "$BATS_TEST_TMPDIR/before"
    run bash -c 'source "$1"; OPT_BACKUP_DIR="$2"; phase3_save_system_files' _ "$MIG_TOOL" "$B" </dev/null
    cmp "$B/sysconfig-bootloader" "$BATS_TEST_TMPDIR/before"
    zypper_step
    run bash -c 'source "$1"; ROLLBACK_NVRAM_NOTE=no; ROLLBACK_SYSTEM=running; rollback_restore_system_files "$2"' _ "$MIG_TOOL" "$B" </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp "$F" "$BATS_TEST_TMPDIR/before"
}
