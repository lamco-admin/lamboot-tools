#!/usr/bin/env bats
# What lamboot-diagnose says the file at EFI/BOOT/BOOTX64.EFI is. The answer
# comes from the file's content (the component names in its .sbat section, the
# strings in it, a hash equal to a loader installed elsewhere on the ESP), never
# from the files beside it. LABR-05: A bare LamBoot 0.11.14 sat next to a
# fbx64.efi and was called shim.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

MAKE_LOADER="$BATS_TEST_DIRNAME/fixtures/small/diagnose-common/make-loader.py"
SBAT_HEAD='sbat,1,SBAT Version,sbat,1,https://github.com/rhboot/shim/blob/main/SBAT.md'

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    dc_prepare diagnose-ubuntu-120
    BOOT="$BATS_TEST_TMPDIR/fx/esp/EFI/BOOT"
}

secure_boot() {
    printf '\x07\x00\x00\x00\x0'"$1" > "$BATS_TEST_TMPDIR/fx/efivars/SecureBoot-$(dc_guid SecureBoot)"
}

# fallback_is ARGS... : make EFI/BOOT/BOOTX64.EFI from make-loader.py ARGS.
fallback_is() {
    rm -f "$BOOT/BOOTX64.EFI" "$BOOT/bootx64.efi"
    python3 "$MAKE_LOADER" "$BOOT/BOOTX64.EFI" "$@"
}

with_helpers() { : > "$BOOT/fbx64.efi"; : > "$BOOT/mmx64.efi"; }
without_helpers() { rm -f "$BOOT/fbx64.efi" "$BOOT/mmx64.efi"; }

# said KIND HOW: the esp.fallback_path finding names KIND, found by HOW.
said() {
    dc_run --category esp
    printf '%s' "$output" | jq -e --arg k "$1" --arg h "$2" \
        '.findings[] | select(.id == "esp.fallback_path") | .context.loader == $k and .context.identified == $h' >/dev/null \
        || { printf 'wanted %s by %s, got: ' "$1" "$2" >&2; printf '%s' "$output" | jq -c '.findings[] | select(.id == "esp.fallback_path") | .context' >&2; return 1; }
}

@test "the file the lab found on VM 120, a bare LamBoot 0.11.14 beside fbx64.efi, is LamBoot and not shim (LABR-05)" {
    secure_boot 1
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .context.loader == "lamboot" and .context.identified == "strings" and .status == "warn" and (.message | test("shim isn.t in front")) and (.message | test("is shim") | not)' >/dev/null
}

@test "shim is recognized by its SBAT component names, with or without fbx64.efi beside it" {
    secure_boot 1
    fallback_is --sbat "$SBAT_HEAD\\nshim,4,UEFI shim,shim,1,x\\nshim.ubuntu,1,Ubuntu,shim,15.8,x" --utf16 MokManager
    with_helpers;    said shim sbat
    without_helpers; said shim sbat
}

@test "shim without an SBAT section is recognized by the strings it carries" {
    secure_boot 1
    fallback_is --utf16 'MokManager' --utf16 '\\mmx64.efi'
    with_helpers;    said shim strings
    without_helpers; said shim strings
}

@test "GRUB is GRUB by its SBAT name even though it carries shim_lock strings, with or without fbx64.efi" {
    secure_boot 1
    fallback_is --sbat "$SBAT_HEAD\\ngrub,4,Free Software Foundation,grub,2.06,x\\ngrub.ubuntu,1,Ubuntu,grub2,2.06,x" --ascii 'GRUB version' --utf16 shim_lock
    with_helpers;    said grub sbat
    without_helpers; said grub sbat
}

@test "GRUB without an SBAT section is GRUB by its strings and not shim" {
    secure_boot 1
    fallback_is --ascii 'grub_main' --utf16 shim_lock
    with_helpers;    said grub strings
    without_helpers; said grub strings
}

@test "systemd-boot is recognized by its strings, with or without fbx64.efi" {
    secure_boot 0
    fallback_is --ascii 'systemd-boot 257'
    with_helpers;    said systemd-boot strings
    without_helpers; said systemd-boot strings
}

@test "Limine is recognized by the text every version since 6 carries, with or without fbx64.efi" {
    secure_boot 0
    fallback_is --ascii 'Limine 12.12.0' --ascii 'limine:config:'
    with_helpers;    said limine strings
    without_helpers; said limine strings
}

@test "a bare LamBoot is LamBoot by its strings, with or without fbx64.efi" {
    secure_boot 1
    fallback_is --ascii 'lamboot,0.11.14,https://github.com/lamco-admin/lamboot' --ascii 'systemd-boot'
    with_helpers;    said lamboot strings
    without_helpers; said lamboot strings
}

@test "LamBoot behind shim: the fallback is shim, and the LamBoot loader beside it doesn't change that" {
    secure_boot 1
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot"
    python3 "$MAKE_LOADER" "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/lambootx64.efi" --ascii 'lamboot,0.17.1'
    fallback_is --sbat "$SBAT_HEAD\\nshim,4,UEFI shim,shim,1,x" --utf16 MokManager --utf16 '\\lambootx64.efi'
    with_helpers;    said shim sbat
    without_helpers; said shim sbat
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "pass" and .title == "Fallback loader is shim"' >/dev/null
}

@test "a PE the scan can't name is unknown, with fbx64.efi beside it and without, and it isn't a pass on Secure Boot" {
    secure_boot 1
    fallback_is --ascii 'nothing a loader would say'
    with_helpers;    said unknown none
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status != "pass" and (.message | test("can.t name")) and (.message | test("is shim") | not)' >/dev/null
    without_helpers; said unknown none
}

@test "an unknown PE with Secure Boot off is reported as unknown in the words, not as shim" {
    secure_boot 0
    fallback_is --ascii 'nothing a loader would say'
    with_helpers
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .context.loader == "unknown" and (.message | test("unknown")) and (.message | test("Secure Boot is off")) and (.message | test("next to it") | not)' >/dev/null
}

@test "a file identical to the installed shim is shim by its hash when its own content says nothing" {
    secure_boot 1
    cp "$BATS_TEST_TMPDIR/fx/esp/EFI/ubuntu/shimx64.efi" "$BOOT/BOOTX64.EFI"
    with_helpers
    said shim hash
}

@test "the scan and lamboot-repair ask the same library function" {
    grep -q 'lamboot_identify_loader' "$BATS_TEST_DIRNAME/../tools/lamboot-repair"
    ! grep -q '^_identify_loader()' "$BATS_TEST_DIRNAME/../tools/lamboot-repair"
}

@test "a large shim is named by its strings, without python3" {
    # The real one has about 1 MB: what reads it for grep is still busy when
    # grep has its match.
    secure_boot 1
    fallback_is --sbat "$SBAT_HEAD\\nshim,4,UEFI shim,shim,1,x" --utf16 MokManager
    head -c 2000000 /dev/zero | tr '\0' x >> "$BOOT/BOOTX64.EFI"
    dc_stub python3 "exit 1"
    said shim strings
}

@test "without python3 the strings still name the loader" {
    secure_boot 1
    fallback_is --sbat "$SBAT_HEAD\\nshim,4,UEFI shim,shim,1,x" --utf16 MokManager
    dc_stub python3 "exit 1"
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .context.loader == "shim" and .context.identified == "strings"' >/dev/null
}
