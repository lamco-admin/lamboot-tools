#!/usr/bin/env bats
# Phase 9 registers the loader the GRUB installer actually wrote, and only a
# file that is there (T1-20): on Debian grub-install wrote EFI/ubuntu while the
# NVRAM entry named \EFI\debian\grubx64.efi, a file that did not exist.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/sysroot/boot/efi"
    mkdir -p "$ESP"
}

phase9() {
    run bash -c '
        source "$1"
        _efivars_available() { return 0; }
        populate_fallback_path() { :; }
        detect_distro() { printf debian; }
        OPT_DISK=/dev/vdb; OPT_BOOTLOADER="$2"; LAMBOOT_PHASE5_ESP_PARTNUM=1
        GRUB_BOOTLOADER_ID="${3:-}"
        eval "${4:-}"
        to_uefi_phase_9_uefi_entry' _ "$MIG_TOOL" "${1:-grub-efi}" "${2:-}" "${3:-}" </dev/null
}

@test "on Debian the entry names EFI/ubuntu when that is what grub-install wrote" {
    migrate_fake_pe "$ESP/EFI/ubuntu/shimx64.efi" shim
    migrate_fake_pe "$ESP/EFI/ubuntu/grubx64.efi" grub
    phase9 grub-efi ubuntu
    [ "$status" -eq 0 ]
    grep -qF 'efibootmgr --create --disk /dev/vdb --part 1 --loader \EFI\ubuntu\shimx64.efi' "$STUB_LOG"
    ! grep -q 'debian' "$STUB_LOG"
}

@test "without a shim the entry points at grubx64.efi" {
    migrate_fake_pe "$ESP/EFI/ubuntu/grubx64.efi" grub
    phase9 grub-efi ubuntu
    [ "$status" -eq 0 ]
    grep -qF -- '--loader \EFI\ubuntu\grubx64.efi' "$STUB_LOG"
}

@test "the directory named by the installer's id wins over another distro's" {
    migrate_fake_pe "$ESP/EFI/fedora/shimx64.efi" other
    migrate_fake_pe "$ESP/EFI/ubuntu/shimx64.efi" mine
    phase9 grub-efi ubuntu
    [ "$status" -eq 0 ]
    grep -qF -- '--loader \EFI\ubuntu\shimx64.efi' "$STUB_LOG"
}

@test "two candidates and none named by the installer is a refusal, not a pick" {
    migrate_fake_pe "$ESP/EFI/fedora/shimx64.efi" a
    migrate_fake_pe "$ESP/EFI/opensuse/shimx64.efi" b
    phase9 grub-efi ubuntu
    [ "$status" -ne 0 ]
    ! grep -q '^efibootmgr --create' "$STUB_LOG"
}

@test "no loader on the ESP means no entry is created for a file that isn't there" {
    mkdir -p "$ESP/EFI/BOOT"
    phase9 grub-efi ubuntu
    [ "$status" -ne 0 ]
    [[ "$output" == *"not creating an entry"* ]]
    ! grep -q '^efibootmgr --create' "$STUB_LOG"
}

@test "BOOT, LamBoot and systemd directories are never taken for GRUB's" {
    migrate_fake_pe "$ESP/EFI/BOOT/BOOTX64.EFI" x
    migrate_fake_pe "$ESP/EFI/LamBoot/shimx64.efi" y
    migrate_fake_pe "$ESP/EFI/ubuntu/grubx64.efi" g
    phase9 grub-efi ""
    [ "$status" -eq 0 ]
    grep -qF -- '--loader \EFI\ubuntu\grubx64.efi' "$STUB_LOG"
}

@test "a LamBoot entry requires lambootx64.efi on the ESP" {
    phase9 lamboot ""
    [ "$status" -ne 0 ]
    migrate_fake_pe "$ESP/EFI/LamBoot/lambootx64.efi" lb
    phase9 lamboot ""
    [ "$status" -eq 0 ]
    grep -qF -- '--loader \EFI\LamBoot\lambootx64.efi' "$STUB_LOG"
}

@test "the label says what the entry boots" {
    run bash -c 'source "$1"; entry_label grub-efi; echo; entry_label lamboot; echo; entry_label systemd-boot' _ "$MIG_TOOL"
    [[ "${lines[0]}" == "GRUB (lamboot-migrate "* ]]
    [[ "${lines[1]}" == "LamBoot" ]]
    [[ "${lines[2]}" == "systemd-boot (lamboot-migrate "* ]]
}

@test "under --dry-run the plan is printed and nothing is created" {
    phase9 grub-efi ubuntu 'LAMBOOT_DRY_RUN=1'
    [ "$status" -eq 0 ]
    [[ "$output" == *"is a plan"* ]]
    ! grep -q '^efibootmgr --create' "$STUB_LOG"
}

@test "rollback deletes the entries this tool labeled, GRUB ones included, and no others" {
    export MIG_FIRMWARE=uefi
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK" STUB_PTTYPE=dos
    migrate_converted_disk "$DISK"
    export STUB_EFIBOOTMGR='BootOrder: 0003,0001\nBoot0001* debian\tHD(1,GPT,x)\nBoot0003* GRUB (lamboot-migrate 2026-12-24)\tHD(1,GPT,x)\nBoot0004* LamBoot-migrated 2026-12-24\tHD(1,GPT,x)'
    dir=$(migrate_to_uefi_backup "$DISK")
    run bash -c 'printf "rollback\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    grep -q -- '--bootnum 0003 --delete-bootnum' "$STUB_LOG"
    grep -q -- '--bootnum 0004 --delete-bootnum' "$STUB_LOG"
    ! grep -q -- '--bootnum 0001' "$STUB_LOG"
}

# ── LamBoot's entry is called what lamboot-install calls it ──────────────

OURS=aaaaaaaa-1111-2222-3333-444444444444
THEIRS=bbbbbbbb-1111-2222-3333-444444444444
LOADER='\\EFI\\LamBoot\\shimx64.efi'

lb_line() { printf 'Boot%s* %s\\tHD(1,GPT,%s,0x800,0x100000)/File(%s)' "$1" "$2" "$3" "$LOADER"; }

rollback_converted() {
    export MIG_FIRMWARE=uefi
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK" STUB_PTTYPE=dos
    migrate_converted_disk "$DISK"
    dir=$(migrate_to_uefi_backup "$DISK")
}

do_rollback() { run bash -c 'printf "rollback\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"; }

deleted() { grep -q -- "--bootnum $1 --delete-bootnum" "$STUB_LOG"; }

@test "rollback deletes the LamBoot entry this run recorded, and keeps every other one" {
    rollback_converted
    printf '%s %s\n' "$OURS" '\EFI\LamBoot\shimx64.efi' > "$dir/boot-entry.made"
    # 0005 was there before the run.
    { echo 'BootOrder: 0005'; printf "$(lb_line 0005 LamBoot $OURS)\n"; } > "$dir/efi-vars.txt"
    export STUB_EFIBOOTMGR="BootOrder: 0003\n$(lb_line 0003 LamBoot $OURS)\n$(lb_line 0004 LamBoot $THEIRS)\n$(lb_line 0005 LamBoot $OURS)\n$(lb_line 0006 'LamBoot (old)' $OURS)"
    do_rollback
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    deleted 0003
    ! deleted 0004
    ! deleted 0005
    ! deleted 0006
}

@test "an entry made by hand on the ESP the run created is deleted with it" {
    rollback_converted
    printf 'format 1\npartuuid %s\n' "$OURS" > "$dir/esp-created.txt"
    printf 'loader %s\npartuuid %s\n' '\EFI\LamBoot\shimx64.efi' "$OURS" > "$dir/boot-entry.deferred"
    export STUB_EFIBOOTMGR="BootOrder: 0003\n$(lb_line 0003 LamBoot $OURS)\n$(lb_line 0004 LamBoot $THEIRS)"
    do_rollback
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    deleted 0003
    ! deleted 0004
}

@test "a backup of an earlier version rolls back its own label and leaves a LamBoot entry alone" {
    rollback_converted
    export STUB_EFIBOOTMGR="BootOrder: 0003\n$(lb_line 0003 'LamBoot-migrated 2026-12-24' $OURS)\n$(lb_line 0004 LamBoot $THEIRS)"
    do_rollback
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    deleted 0003
    ! deleted 0004
}
