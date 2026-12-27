#!/usr/bin/env bats
# A BIOS-booted conversion can't write the firmware's boot entry, so it leaves a
# one-shot that makes it at the first UEFI boot (boot-entry-armed).

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

load support/dev-only
load fixtures/small/lamboot-install-stub

setup() {
    lg_setup
    export LAMBOOT_GRUB_STATE_DIR="$BATS_TEST_TMPDIR/state" LAMBOOT_GRUB_ROOT="$BATS_TEST_TMPDIR/sys"
    mkdir -p "$LAMBOOT_GRUB_ROOT/run/systemd/system" "$LAMBOOT_GRUB_ROOT/etc/systemd/system"
    UNIT="$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-boot-entry.service"
    ARMED="$LAMBOOT_GRUB_STATE_DIR/boot-entry.armed"
    DONE="$LAMBOOT_GRUB_STATE_DIR/boot-entry.result"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

arm() {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    printf 'loader \\EFI\\debian\\shimx64.efi\nlabel debian (lamboot-migrate 2026-12-25)\nesp_mount /boot/efi\n' > "$ARMED"
    printf '[Unit]\n' > "$UNIT"
}

boot_step() {
    export MIG_FIRMWARE=uefi STUB_MOUNTED="/boot/efi" STUB_ESP_SOURCE="${ROOTDISK}2"
    export STUB_PARTS="$ROOTDISK
${ROOTDISK}2 2" STUB_LSBLK_OUT="$ROOTDISK"
    migrate_run boot-entry-armed "$@"
}

@test "a BIOS conversion installs the one-shot, which runs only under UEFI and calls the tool by path" {
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^ConditionFirmware=uefi$' "$UNIT"
    grep -q "^ExecStart=-$MIG_REPO/tools/lamboot-migrate boot-entry-armed\$" "$UNIT"
    grep -q '^loader \\EFI\\' "$ARMED"
    grep -q '^systemctl enable lamboot-migrate-boot-entry.service' "$STUB_LOG"
    [[ "$output" == *"made by itself at the first UEFI boot"* ]]
}

@test "a dry run installs no one-shot" {
    lg_run --dry-run
    [ ! -e "$UNIT" ]
    [ ! -e "$ARMED" ]
}

@test "at the first UEFI boot the entry is made, recorded, and the one-shot removes itself" {
    arm
    export STUB_EFIBOOTMGR='BootOrder: 0000'
    boot_step
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^efibootmgr --create --disk $ROOTDISK --part 2 --loader \\\\EFI\\\\debian\\\\shimx64.efi" "$STUB_LOG"
    grep -q '^outcome created$' "$DONE"
    [ ! -e "$UNIT" ] && [ ! -e "$ARMED" ]
}

@test "when the entry is already there nothing is written and it says so" {
    arm
    export STUB_EFIBOOTMGR='Boot0001* debian\tHD(2,GPT,x)/File(\\EFI\\debian\\shimx64.efi)'
    boot_step
    [ "$status" -eq 0 ]
    ! grep -q '^efibootmgr --create' "$STUB_LOG"
    grep -q '^outcome present$' "$DONE"
    [[ "$output" == *"already"* ]]
    [ ! -e "$UNIT" ]
}

@test "when efibootmgr fails it records that, disables itself and status gives the command" {
    arm
    export STUB_EFIBOOTMGR_FAIL=1
    boot_step
    [ "$status" -eq 0 ]
    grep -q '^outcome failed$' "$DONE"
    [ ! -e "$UNIT" ]
    export STUB_PTTYPE_vda=gpt
    migrate_run status
    [[ "$output" == *"one-shot"*"failed"* ]]
}

@test "with nothing armed boot-entry-armed changes nothing" {
    boot_step
    [ "$status" -eq 0 ]
    ! grep -q '^efibootmgr --create' "$STUB_LOG"
}

@test "boot-entry-armed under BIOS does nothing and stays armed" {
    arm
    export MIG_FIRMWARE=bios
    migrate_run boot-entry-armed
    [ -e "$ARMED" ] && [ -e "$UNIT" ]
}

@test "status reports the armed one-shot" {
    arm
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vda=gpt
    migrate_run status
    [[ "$output" == *"at the next UEFI boot"* ]]
}

@test "--disarm removes the one-shot and its state" {
    arm
    migrate_run boot-entry-armed --disarm
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ ! -e "$UNIT" ] && [ ! -e "$ARMED" ]
    grep -q '^systemctl disable lamboot-migrate-boot-entry.service' "$STUB_LOG"
}

@test "rollback removes the one-shot" {
    lg_run --yes
    [ -e "$UNIT" ]
    export STUB_PTTYPE_vda=gpt
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$(lg_backup_dir)"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ ! -e "$UNIT" ] && [ ! -e "$ARMED" ]
}

@test "package removal disarms the boot entry one-shot" {
    lbt_checkout_only packaging/deb
    for f in packaging/deb/debian/lamboot-migrate.prerm packaging/rpm/lamboot-migrate-standalone.spec packaging/rpm/lamboot-tools.spec packaging/rpm/lamboot-tools-bin.spec Makefile; do
        grep -q 'boot-entry-armed --disarm' "$MIG_REPO/$f" || { echo "$f" >&2; return 1; }
    done
}

# A firmware that keeps what is created in it.
stateful_efibootmgr() {
    export NV="$BATS_TEST_TMPDIR/nv"
    : > "$NV"
    cat > "$BATS_TEST_TMPDIR/stubs/efibootmgr" <<'EFI'
#!/bin/bash
printf 'efibootmgr %s\n' "$*" >> "$STUB_LOG"
if [[ " $* " == *" --create "* ]]; then
    while [[ $# -gt 0 ]]; do
        case "$1" in --label) label="$2" ;; --loader) loader="$2" ;; esac
        shift
    done
    printf 'Boot%04d* %s\tHD(1,GPT,%s,0x800,0x100000)/File(%s)\n' "$(($(wc -l < "$NV") + 1))" "$label" "$STUB_PARTUUID" "$loader" >> "$NV"
else
    cat "$NV"
fi
EFI
    chmod +x "$BATS_TEST_TMPDIR/stubs/efibootmgr"
}

@test "an update after the conversion finds the one-shot's LamBoot entry and makes no second one" {
    export STUB_PARTUUID=aaaaaaaa-1111-2222-3333-444444444444
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64.efi" unsigned
    lbi_stub_write "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    stateful_efibootmgr
    boot_step
    [ "$(wc -l < "$NV")" -eq 1 ] || { cat "$NV" >&2; return 1; }
    MIG_FIRMWARE=uefi "$BATS_TEST_TMPDIR/stubs/lamboot-install" --update
    [ "$(wc -l < "$NV")" -eq 1 ] || { cat "$NV" >&2; return 1; }
    grep -q "^$STUB_PARTUUID " "$(lg_backup_dir)/boot-entry.made"
}

@test "another disk's LamBoot entry doesn't count as this system's" {
    export STUB_PARTUUID=aaaaaaaa-1111-2222-3333-444444444444
    lg_run --yes
    stateful_efibootmgr
    printf 'Boot0001* LamBoot\tHD(1,GPT,bbbbbbbb-1111-2222-3333-444444444444,0x800,0x1)/File(\\EFI\\LamBoot\\lambootx64.efi)\n' > "$NV"
    boot_step
    [ "$(wc -l < "$NV")" -eq 2 ] || { cat "$NV" >&2; return 1; }
}
