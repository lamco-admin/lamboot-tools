#!/usr/bin/env bats
# The check that a bootloader is an intact UEFI program: a minimal install has
# no `file`, and the check was skipped there without a word.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

ID=bootloader.grub.pe_format

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
}

# grub_is CONTENT: a system whose only GRUB is that file, on a machine without
# `file`.
grub_is() {
    dc_prepare diagnose-fedora-201
    local fx="$BATS_TEST_TMPDIR/fx"
    dc_stub file 'exit 127'
    rm -rf "$fx/esp/EFI/fedora"
    mkdir -p "$fx/esp/EFI/fedora"
    cp "$1" "$fx/esp/EFI/fedora/grubx64.efi"
    dc_run --category bootloader
}

status_of() { printf '%s' "$output" | jq -r --arg id "$ID" '.findings[] | select(.id == $id) | "\(.severity) \(.status)"'; }

@test "without file, an intact GRUB passes the format check" {
    grub_is "$DC_FIXTURES/diagnose-common/pe32plus.efi"
    [ "$(status_of)" = "info pass" ] || { echo "$output" >&2; return 1; }
}

@test "without file, a damaged GRUB is critical" {
    printf 'not a program\n' > "$BATS_TEST_TMPDIR/broken.efi"
    grub_is "$BATS_TEST_TMPDIR/broken.efi"
    [ "$(status_of)" = "critical fail" ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"is something else; UEFI requires PE32+"* ]]
}
