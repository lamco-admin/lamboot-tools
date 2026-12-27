#!/usr/bin/env bats
# lamboot-diagnose: a package update put back files that lamboot-migrate had
# taken away when it disabled GRUB. A lone CSV is the worse case.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

ID=bootloader.grub.returned

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    dc_prepare diagnose-fedora-201
    FX="$BATS_TEST_TMPDIR/fx"
    export LAMBOOT_GRUB_STATE_DIR="$BATS_TEST_TMPDIR/grub-state"
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR" "$BATS_TEST_TMPDIR/rec" "$FX/esp/EFI/debian" "$FX/esp/EFI/BOOT"
    rm -f "$FX/esp/EFI/debian/"*
    printf '{\n  "esp": "%s",\n  "esp_dir": "EFI/debian",\n  "removal_mode": "disabled"\n}\n' "$FX/esp" > "$BATS_TEST_TMPDIR/rec/REMOVAL.json"
    printf '%s\n' "$BATS_TEST_TMPDIR/rec/REMOVAL.json" > "$LAMBOOT_GRUB_STATE_DIR/remove-grub.last"
    printf 'UEFI shim\n' > "$FX/esp/EFI/debian/shimx64.efi"
    : > "$FX/esp/EFI/BOOT/fbx64.efi"
}

field() { printf '%s' "$output" | jq -r --arg id "$ID" ".findings[] | select(.id == \$id) | $1"; }

@test "nothing back, no finding" {
    dc_run --category bootloader
    [ -z "$(field .id)" ]
}

@test "a CSV back without its GRUB is an error that names the command" {
    printf 'x\n' > "$FX/esp/EFI/debian/BOOTX64.CSV"
    dc_run --category bootloader
    [ "$(field .severity)" == error ] || { echo "$output" >&2; return 1; }
    [[ "$(field .message)" == *"EFI/debian/BOOTX64.CSV"* && "$(field .message)" == *disabled* ]]
    [ "$(field .remediation.command)" == 'sudo lamboot-migrate to-lamboot --remove-grub' ]
}

@test "GRUB back with its CSV is a warning" {
    printf 'x\n' > "$FX/esp/EFI/debian/BOOTX64.CSV"
    printf 'x\n' > "$FX/esp/EFI/debian/grubx64.efi"
    dc_run --category bootloader
    [ "$(field .severity)" == warning ]
}
