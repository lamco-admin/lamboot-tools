#!/usr/bin/env bats
# lamboot_identify_loader: what an EFI binary is, by its content only.

setup() {
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    MAKE="$BATS_TEST_DIRNAME/fixtures/small/lib-loader/make-loader.py"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/BOOT"
    F="$ESP/EFI/BOOT/BOOTX64.EFI"
    HEAD='sbat,1,SBAT Version,sbat,1,x'
}

identify() { bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; lamboot_identify_loader "$2" "$3"' _ "$REPO" "$F" "$ESP" | cut -f1,2 | tr '\t' ' '; }
make_it() { rm -f "$F"; python3 "$MAKE" "$F" "$@"; }
# said "KIND HOW": with and without a shim's helpers beside the file.
said() {
    [ "$(identify)" = "$1" ] || { echo "got $(identify)"; return 1; }
    : > "$ESP/EFI/BOOT/fbx64.efi"; : > "$ESP/EFI/BOOT/mmx64.efi"
    [ "$(identify)" = "$1" ]
}

@test "shim by its SBAT name, and by its strings" {
    make_it --sbat "$HEAD\\nshim,4,UEFI shim,shim,1,x" --utf16 MokManager
    said "shim sbat"
    make_it --utf16 MokManager
    [ "$(identify)" = "shim strings" ]
}

@test "GRUB is GRUB although it carries shim_lock" {
    make_it --sbat "$HEAD\\ngrub,4,FSF,grub,2.06,x" --utf16 shim_lock
    said "grub sbat"
    make_it --ascii grub_main --utf16 shim_lock
    [ "$(identify)" = "grub strings" ]
}

@test "systemd-boot" {
    make_it --sbat "$HEAD\\nsystemd-boot,1,The systemd Developers,systemd,257,x"
    said "systemd-boot sbat"
    make_it --ascii 'systemd-boot'
    [ "$(identify)" = "systemd-boot strings" ]
}

@test "a bare LamBoot is LamBoot, even beside a shim's helpers and naming systemd-boot" {
    make_it --ascii 'LamBoot 0.11.14' --ascii 'systemd-boot'
    said "lamboot strings"
}

@test "LamBoot behind shim: the fallback is shim and LamBoot's own file is LamBoot" {
    make_it --sbat "$HEAD\\nshim,4,UEFI shim,shim,1,x" --utf16 '\lambootx64.efi'
    mkdir -p "$ESP/EFI/LamBoot"
    python3 "$MAKE" "$ESP/EFI/LamBoot/lambootx64.efi" --ascii 'LamBoot 0.17.1'
    said "shim sbat"
    F="$ESP/EFI/LamBoot/lambootx64.efi"
    [ "$(identify)" = "lamboot strings" ]
}

@test "a PE that carries nothing is unknown, and a copy of an installed loader is known by its bytes" {
    make_it --ascii 'some program'
    said "unknown none"
    mkdir -p "$ESP/EFI/ubuntu"; cp "$F" "$ESP/EFI/ubuntu/shimx64.efi"
    [ "$(identify)" = "shim hash" ]
}

@test "a missing file is unknown, and without python3 the strings still answer" {
    F="$ESP/none.efi"
    [ "$(identify)" = "unknown none" ]
    F="$ESP/EFI/BOOT/BOOTX64.EFI"
    make_it --sbat "$HEAD\\ngrub,4,FSF,grub,2.06,x" --ascii grub_efi
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; python3() { return 1; }; command() { [[ "$2" == python3 ]] && return 1; builtin command "$@"; }; lamboot_identify_loader "$2"' _ "$REPO" "$F"
    [[ "$output" == grub$'\t'strings* ]]
}
