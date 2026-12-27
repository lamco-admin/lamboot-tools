#!/usr/bin/env bats
# A Debian system that an earlier to-uefi converted has its GRUB in EFI/ubuntu:
# diagnose names it and the grub-install line that moves it.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

ID=bootloader.grub.wrong_esp_dir

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
}

# system OSRELEASE DIR...: a tree with that os-release and GRUB in each EFI/DIR.
system() {
    dc_prepare diagnose-fedora-201
    local fx="$BATS_TEST_TMPDIR/fx" d
    printf '%b' "$1" > "$fx/root/etc/os-release"
    shift
    rm -rf "$fx/esp/EFI/fedora" "$fx/esp/EFI/debian" "$fx/esp/EFI/ubuntu"
    mkdir -p "$fx/root/boot/grub"
    : > "$fx/root/boot/grub/grub.cfg"
    for d in "$@"; do
        mkdir -p "$fx/esp/EFI/$d"
        cp "$DC_FIXTURES/diagnose-common/pe32plus.efi" "$fx/esp/EFI/$d/grubx64.efi"
    done
    dc_run --category bootloader
}

found() { printf '%s' "$output" | jq -r --arg id "$ID" '[.findings[] | select(.id == $id and .status == "warn")] | length'; }
field() { printf '%s' "$output" | jq -r --arg id "$ID" ".findings[] | select(.id == \$id) | $1"; }

@test "Debian with GRUB only in EFI/ubuntu gets the finding with the exact fix" {
    system 'ID=debian\n' ubuntu
    [ "$(found)" = 1 ] || { echo "$output" >&2; return 1; }
    [[ "$(field .message)" == *"shim"* && "$(field .message)" == *"package update"* ]]
    [[ "$(field .remediation.command)" == "sudo grub-install --target=x86_64-efi --efi-directory="*" --bootloader-id=debian" ]]
    [[ "$(field .message)" == *"EFI/ubuntu"* && "$(field .message)" == *"efibootmgr"* ]]
}

@test "Ubuntu with GRUB in EFI/ubuntu is right" {
    system 'ID=ubuntu\nID_LIKE=debian\n' ubuntu
    [ "$(found)" = 0 ]
}

@test "Linux Mint uses EFI/ubuntu" {
    system 'ID=linuxmint\nID_LIKE="ubuntu debian"\n' ubuntu
    [ "$(found)" = 0 ]
}

@test "an Ubuntu derivative the list doesn't name, by ID_LIKE, uses EFI/ubuntu" {
    system 'ID=tuxedo\nID_LIKE="ubuntu debian"\n' ubuntu
    [ "$(found)" = 0 ]
}

@test "Debian with its own EFI/debian beside an Ubuntu install's EFI/ubuntu is right" {
    system 'ID=debian\n' debian ubuntu
    [ "$(found)" = 0 ]
}

@test "Fedora beside an EFI/ubuntu is another system's directory, not this one's" {
    system 'ID=fedora\n' ubuntu
    [ "$(found)" = 0 ]
}

@test "Devuan's directory is debian" {
    system 'ID=devuan\nID_LIKE=debian\n' ubuntu
    [ "$(found)" = 1 ]
    [[ "$(field .remediation.command)" == *"--bootloader-id=debian" ]]
}

@test "a Debian system that doesn't use GRUB isn't told about another system's EFI/ubuntu" {
    system 'ID=debian\n' ubuntu
    rm "$BATS_TEST_TMPDIR/fx/root/boot/grub/grub.cfg"
    dc_run --category bootloader
    [ "$(found)" = 0 ]
}
