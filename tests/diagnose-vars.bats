#!/usr/bin/env bats
# lamboot-diagnose --offline DISK --vars-file FILE reads the firmware variables
# from the VM's OVMF_VARS image instead of skipping them (D7). The image is the
# Microsoft-enrolled OVMF_VARS that edk2-ovmf installs; a test skips without it.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

VARS=/usr/share/OVMF/OVMF_VARS_4M.ms.fd

setup() {
    lbt_need jq
    lbt_need virt-fw-vars
    [ -r "$VARS" ] || skip "no OVMF_VARS_4M.ms.fd on this machine"
    dc_isolate
    dc_materialize diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    : > "$BATS_TEST_TMPDIR/disk.img"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
offline_setup() {
    LAMBOOT_OFFLINE_ACTIVE=1
    LAMBOOT_OFFLINE_LOOP_DEV=/dev/loop9
    LAMBOOT_OFFLINE_ESP='$BATS_TEST_TMPDIR/fx/esp'
    LAMBOOT_OFFLINE_ROOT='$BATS_TEST_TMPDIR/fx/root'
}
OVR
    dc_driver lamboot-diagnose "$BATS_TEST_TMPDIR/overrides.sh"
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

scan() {
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img" "$@"
}

@test "the key lists come from the VARS image, with Secure Boot on and user mode" {
    scan --vars-file "$VARS" --category secure_boot
    [ "$(f secure_boot.enabled '.status')" = "pass" ]
    [ "$(f secure_boot.setup_mode '.status')" = "pass" ]
    [ "$(f secure_boot.pk '"\(.status) \(.context.certificates)"')" = "pass 1" ]
    [ "$(f secure_boot.kek '.status')" = "pass" ]
    [ "$(f secure_boot.db '.status')" = "pass" ]
    [ "$(f secure_boot.dbx '.status')" = "pass" ]
    [ "$(f secure_boot.ms_2023 '.context.db_2011')" = "true" ]
}

@test "a store with keys that no VM has started with has Secure Boot on" {
    virt-fw-vars --input "$VARS" --delete SecureBootEnable --output "$BATS_TEST_TMPDIR/new.fd" >/dev/null 2>&1
    scan --vars-file "$BATS_TEST_TMPDIR/new.fd" --category secure_boot
    [ "$(f secure_boot.enabled '.status')" = "pass" ] || { echo "$output" >&2; return 1; }
}

@test "the same scan without --vars-file skips every one of them" {
    scan --category secure_boot
    [ "$(f secure_boot.enabled '.status')" = "skip" ]
    [ -z "$(f secure_boot.pk '.id')" ]
}

@test "an image with no Platform Key is setup mode and Secure Boot off" {
    virt-fw-vars --input /usr/share/OVMF/OVMF_VARS_4M.fd --output "$BATS_TEST_TMPDIR/empty.fd" >/dev/null 2>&1
    scan --vars-file "$BATS_TEST_TMPDIR/empty.fd" --category secure_boot
    [ "$(f secure_boot.setup_mode '.severity')" = "warning" ]
    [ "$(f secure_boot.enabled '.severity')" = "warning" ]
}

@test "the boot entries are counted from the image" {
    # Debian's image has entries of its own, Ubuntu's has none.
    local before
    scan --vars-file "$VARS" --category boot_entries
    before=$(f boot_entries.count '.context.count')
    virt-fw-vars --input "$VARS" --append-boot-filepath /EFI/BOOT/BOOTX64.EFI --output "$BATS_TEST_TMPDIR/one.fd" >/dev/null 2>&1
    scan --vars-file "$BATS_TEST_TMPDIR/one.fd" --category boot_entries
    [ "$(f boot_entries.count '.status')" = "pass" ]
    [ "$(f boot_entries.count '.context.count')" = "$((before + 1))" ]
    [ "$(f boot_entries.target_exists '.status')" = "skip" ]
}

@test "--vars-file without --offline is a usage error, and a file that isn't a variable store is refused" {
    run --separate-stderr lamboot-diagnose-driver --json --vars-file "$VARS"
    [ "$status" -eq 1 ]
    printf 'junk' > "$BATS_TEST_TMPDIR/junk.fd"
    scan --vars-file "$BATS_TEST_TMPDIR/junk.fd"
    [ "$status" -eq 4 ]
    scan --vars-file "$BATS_TEST_TMPDIR/missing.fd"
    [ "$status" -eq 4 ]
}

@test "the image is read, never written" {
    local before
    before=$(sha256sum "$VARS")
    scan --vars-file "$VARS" --category secure_boot
    [ "$(sha256sum "$VARS")" = "$before" ]
}
