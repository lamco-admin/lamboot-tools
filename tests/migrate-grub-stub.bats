#!/usr/bin/env bats
# The ESP's grub.cfg has to search for the filesystem /boot is on. The stubs
# are the text each distribution's GRUB installer writes.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

BOOT_UUID=89fe429f-4cd8-491c-b879-829f5e850af9
OTHER=11111111-2222-3333-4444-555555555555

setup() {
    mc_setup
    T="$BATS_TEST_TMPDIR/target"
    mkdir -p "$T/boot/grub2" "$T/boot/loader/entries" "$T/boot/efi/EFI/BOOT" "$T/boot/efi/EFI/fedora" "$BATS_TEST_TMPDIR/own"
    printf 'menuentry x {\n linux /vmlinuz\n}\n' > "$T/boot/grub2/grub.cfg"
    : > "$T/boot/vmlinuz-1"
    : > "$T/boot/efi/EFI/BOOT/BOOTX64.EFI"
    printf '#!/bin/bash\necho %s\n' "$BOOT_UUID" > "$BATS_TEST_TMPDIR/own/findmnt"
    chmod +x "$BATS_TEST_TMPDIR/own/findmnt"
    PATH="$BATS_TEST_TMPDIR/own:$PATH"
}

stub_fedora() {
    printf '%s\n' "search --no-floppy --root-dev-only --fs-uuid --set=dev $1" \
        'set prefix=($dev)/grub2' 'export $prefix' 'configfile $prefix/grub.cfg'
}
stub_debian() {   # grub-install, Debian and Ubuntu
    printf '%s\n' "search.fs_uuid $1 root hd0,msdos1 " "set prefix=(\$root)'/grub'" 'configfile $prefix/grub.cfg'
}
stub_opensuse() {   # shim-install
    printf '%s\n' 'set btrfs_relative_path="yes"' 'if [ x$feature_platform_search_hint = xy ]; then' \
        "  search --no-floppy --fs-uuid --set=root --hint='hd0,msdos1' $1" 'else' \
        "  search --no-floppy --fs-uuid --set=root $1" 'fi' \
        'set prefix=(${root})/boot/grub2' 'source "${prefix}/grub.cfg"'
}

check() {   # check STUB UUID: the offline check of a converted target
    "stub_$1" "$2" > "$T/boot/efi/EFI/fedora/grub.cfg"
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT="$2" OPT_BOOTLOADER=grub-efi OPT_METHOD=C
        grub_bootloader_id() { printf fedora; }
        run_method_b_offline_checks' _ "$MIG_TOOL" "$T" </dev/null
}

@test "a Fedora stub for another filesystem fails the offline check" {
    check fedora "$OTHER"
    [ "$status" -eq 1 ]
    [[ "$output" == *"searches for the filesystem $OTHER"*"is on $BOOT_UUID"* ]]
}

@test "a Debian or Ubuntu stub for another filesystem fails the offline check" {
    check debian "$OTHER"
    [ "$status" -eq 1 ]
}

@test "an openSUSE stub for another filesystem fails the offline check" {
    check opensuse "$OTHER"
    [ "$status" -eq 1 ]
    [[ "$output" == *"filesystem $OTHER, but"* ]]
}

@test "stubs that name /boot's filesystem pass, --root-dev-only included" {
    local d
    for d in fedora debian opensuse; do
        check "$d" "$BOOT_UUID"
        [ "$status" -eq 0 ] || { echo "$d: $output"; return 1; }
    done
}

@test "a UUID that can't be read is not judged" {
    printf '#!/bin/bash\nexit 1\n' > "$BATS_TEST_TMPDIR/own/findmnt"
    check fedora "$OTHER"
    [ "$status" -eq 0 ]
}

@test "verify reports a stub for another filesystem" {
    stub_fedora "$OTHER" > "$T/boot/efi/EFI/fedora/grub.cfg"
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT="$2" VERIFY_ESP="$2/boot/efi" VERIFY_ESP_STATE=ok
        grub_bootloader_id() { printf fedora; }
        rc=0; verify_grub_stub_note || rc=$?; echo "rc=$rc"
        printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}" "$LAMBOOT_JSON_FINDINGS"' _ "$MIG_TOOL" "$T" </dev/null
    [[ "$output" == *"rc=1"* ]]
    [[ "$output" == *"migrate.verify.grub_stub"* ]]
}

@test "Method C's closing text says the firmware has to start the root disk too" {
    run grep -c 'put both disks in the boot order' "$MIG_TOOL"
    [ "$output" = 1 ]
}
