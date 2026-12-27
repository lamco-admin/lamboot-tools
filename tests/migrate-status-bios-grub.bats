#!/usr/bin/env bats
# A BIOS GRUB lives in the boot sector and the gap after it, not on an ESP.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    export STUB_PTTYPE_vda=dos STUB_DISKS="$ROOTDISK disk" MIG_ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$MIG_ESP"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

status_of() { run bash -c 'bash "$1" "$2" status --disk "$3" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"; }

@test "status names GRUB in the boot sector of a BIOS system" {
    lg_grub_disk "$ROOTDISK"
    status_of
    [[ "$output" == *"Installed bootloaders: grub (BIOS boot sector)"* ]] || { echo "$output" >&2; return 1; }
}

@test "status says none only when it could look and there is none" {
    /usr/bin/dd if=/dev/zero of="$ROOTDISK" bs=1M count=1 conv=notrunc status=none
    status_of
    [[ "$output" == *"Installed bootloaders: none"* ]] || { echo "$output" >&2; return 1; }
    chmod 000 "$ROOTDISK"
    status_of
    [[ "$output" == *"Installed bootloaders: unknown"* ]] || { echo "$output" >&2; return 1; }
}

@test "status names the boot sector's GRUB beside an ESP this user can't list" {
    lg_grub_disk "$ROOTDISK"
    chmod 000 "$MIG_ESP"
    status_of
    [[ "$output" == *"Installed bootloaders: grub (BIOS boot sector); on the ESP unknown"* ]] || { echo "$output" >&2; return 1; }
}

@test "status names a GRUB that is on the ESP and in the boot sector once" {
    lg_grub_disk "$ROOTDISK"
    mkdir -p "$MIG_ESP/EFI/debian" "$MIG_ESP/EFI/systemd"
    status_of
    [[ "$output" == *"Installed bootloaders: systemd-boot,grub (ESP and BIOS boot sector)"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"grub,grub"* ]] || { echo "$output" >&2; return 1; }
}

@test "status points a BIOS system to preflight, with an MBR table and with GPT without an ESP" {
    local pt
    for pt in dos gpt; do
        export STUB_PTTYPE_vda=$pt STUB_SGDISK_OUT='   1            2048            4095   1024.0 KiB  EF02  BIOS boot'
        status_of
        [[ "$output" == *"This system boots by BIOS. "*"sudo lamboot-migrate preflight"* ]] || { echo "$pt: $output" >&2; return 1; }
        [[ "$output" != *"Ready for"* ]]
    done
}

@test "status doesn't send a converted disk that was booted by BIOS to preflight" {
    export STUB_PTTYPE_vda=gpt STUB_SGDISK_OUT='   3            2048         1050623   512.0 MiB   EF00  EFI System'
    status_of
    [[ "$output" != *"This system boots by BIOS. "* ]] || { echo "$output" >&2; return 1; }
}
