#!/usr/bin/env bats
# lamboot-migrate: a BIOS-booted conversion can't write the firmware's entries,
# so the boot entry is the user's step after the first UEFI boot. The tool says
# so with the exact command, and status and verify report the entry as missing
# until it exists.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    export LAMBOOT_LIB_DIR="$REPO/lib"
    TOOL="$REPO/tools/lamboot-migrate"
    export T="$BATS_TEST_TMPDIR"
    export ESP="$T/esp" BDIR="$T/backup"
    mkdir -p "$ESP/EFI/debian" "$ESP/EFI/BOOT" "$BDIR" "$T/stubs"
    : > "$ESP/EFI/debian/shimx64.efi"
    printf '#!/bin/sh\ncat "%s/nvram"\n' "$T" > "$T/stubs/efibootmgr"; chmod +x "$T/stubs/efibootmgr"
    printf 'BootCurrent: 0002\nBoot0000* UiApp\tFvVol(x)/FvFile(y)\nBoot0002* UEFI QEMU HARDDISK\tPciRoot(0x0)\n' > "$T/nvram"
    PATH="$T/stubs:$PATH"
}

# tool_do SCRIPT: the tool's functions, on the scratch ESP and backup.
# The method is named, so the answer doesn't depend on where the suite runs: a
# container's root looks like live media, which selects Method B.
tool_do() {
    run bash -c '
        source "$1"
        _efivars_available() { [[ -n "${UEFI:-}" ]]; }
        _firmware_is_uefi() { _efivars_available; }
        target_path() { case "$1" in /boot/efi*) printf "%s%s" "$ESP" "${1#/boot/efi}" ;; *) printf "%s" "$1" ;; esac; }
        populate_fallback_path() { :; }
        record_action() { :; }
        print_findings_human() { :; }; emit_json() { :; }; migrate_reboot_if_asked() { :; }
        rollback_hint() { :; }
        OPT_BACKUP_DIR="$BDIR" OPT_VERIFY_PATH="$BDIR" VERIFY_ESP="$ESP" VERIFY_ESP_STATE=ok
        OPT_DISK=/dev/vda OPT_BOOTLOADER=grub-efi LAMBOOT_PHASE5_ESP_PARTNUM=2
        OPT_METHOD=A
        eval "$2"
    ' _ "$TOOL" "$1" 2>&1
}

entry_exists() { printf 'Boot0003* GRUB (lamboot-migrate)\tHD(2,GPT,x)/File(\\EFI\\debian\\shimx64.efi)\n' >> "$T/nvram"; }
NVRAM_CMD='sudo lamboot-migrate to-uefi --stage nvram --backup-dir'

@test "phase 9 on a BIOS boot says no entry was made, gives the command, and records it" {
    tool_do to_uefi_phase_9_uefi_entry
    [ "$status" -eq 0 ]
    [[ "$output" == *"no UEFI boot entry"* ]]
    [[ "$output" == *"$NVRAM_CMD $BDIR"* ]]
    [[ "$output" != *"will be created on first UEFI boot"* ]]
    grep -qx 'loader \\EFI\\debian\\shimx64.efi' "$BDIR/boot-entry.deferred"
}

@test "a dry run on a BIOS boot records nothing" {
    tool_do 'LAMBOOT_DRY_RUN=1; to_uefi_phase_9_uefi_entry'
    [ ! -e "$BDIR/boot-entry.deferred" ]
}

@test "the closing next steps of Method A name the command" {
    tool_do 'to_uefi_phase_9_uefi_entry >/dev/null 2>&1; to_uefi_finish A'
    [[ "$output" == *"Next steps"* ]]
    [[ "$output" == *"$NVRAM_CMD $BDIR"* ]]
}

@test "Method B, which can't resume from the converted system, gets the efibootmgr command" {
    tool_do 'to_uefi_phase_9_uefi_entry >/dev/null 2>&1; to_uefi_finish B'
    [[ "$output" == *"efibootmgr --create --disk /dev/vda --part 2 --loader '\\EFI\\debian\\shimx64.efi'"* ]]
}

@test "verify reports the missing entry although the firmware has entries of its own" {
    tool_do 'to_uefi_phase_9_uefi_entry >/dev/null 2>&1; UEFI=1; verify_check_5_efibootmgr_entries || echo "rc=$?"'
    [[ "$output" == *"rc=1"* ]]
    tool_do 'UEFI=1; verify_check_5_efibootmgr_entries || true; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"'
    [[ "$output" == *"isn't in the firmware"* ]]
}

@test "verify passes once the entry exists" {
    tool_do to_uefi_phase_9_uefi_entry
    entry_exists
    tool_do 'UEFI=1; verify_check_5_efibootmgr_entries && echo passed'
    [[ "$output" == *passed* ]]
}

@test "status says the entry is missing, with the command, and nothing once it exists" {
    tool_do to_uefi_phase_9_uefi_entry
    tool_do 'UEFI=1; migrate_status_boot_entry gpt'
    [[ "$output" == *"$NVRAM_CMD $BDIR"* ]]
    entry_exists
    tool_do 'UEFI=1; migrate_status_boot_entry gpt'
    [[ "$output" != *"$NVRAM_CMD"* ]]
}

@test "status says nothing about an entry after a rollback to MBR" {
    tool_do to_uefi_phase_9_uefi_entry
    tool_do 'migrate_status_boot_entry dos'
    [[ "$output" != *"$NVRAM_CMD"* ]]
}

rolled_back() { printf 'rollback executed\n' > "$BDIR/ROLLBACK.log"; }

@test "after a rollback, verify and status say nothing about the entry" {
    tool_do to_uefi_phase_9_uefi_entry
    rolled_back
    tool_do 'UEFI=1; verify_check_5_efibootmgr_entries; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"'
    [[ "$output" != *"conversion's UEFI boot entry"* && "$output" != *"ran under BIOS"* ]] || { echo "$output" >&2; return 1; }
    tool_do 'UEFI=1; migrate_status_boot_entry gpt'
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

@test "an entry that was made and is gone isn't put down to the BIOS boot" {
    tool_do to_uefi_phase_9_uefi_entry
    printf 'x %s\n' '\EFI\debian\shimx64.efi' > "$BDIR/boot-entry.made"
    for f in 'verify_check_5_efibootmgr_entries; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' 'migrate_status_boot_entry gpt; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"'; do
        tool_do "UEFI=1; $f"
        [[ "$output" == *"was made"* && "$output" == *"no longer"* ]] || { echo "$output" >&2; return 1; }
        [[ "$output" != *"can't write"* && "$output" != *"hasn't been made"* ]] || { echo "$output" >&2; return 1; }
    done
}
