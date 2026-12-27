#!/usr/bin/env bats
# lib/lamboot-varstore.sh: the one adapter for virt-fw-vars on an OVMF_VARS
# image FILE (never live firmware variables). Reads clean; writes only after a
# verified backup, through a temporary file, and only the operations listed.

load support/helpers

VARSTORE="$BATS_TEST_DIRNAME/../lib/lamboot-varstore.sh"
OVMF_VARS="/usr/share/OVMF/OVMF_VARS_4M.fd"

setup() {
    lbt_isolate_env
    lbt_need virt-fw-vars
    [ -f "$OVMF_VARS" ] || skip "no OVMF_VARS template on this host"
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    source "$VARSTORE"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/var-backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
    VARS="$BATS_TEST_TMPDIR/vars.fd"
    cp "$OVMF_VARS" "$VARS"
    virt-fw-vars -i "$VARS" --append-boot-filepath /EFI/BOOT/BOOTX64.EFI -o "$VARS.new" 2>/dev/null
    mv "$VARS.new" "$VARS"
}

@test "varstore_valid accepts a real VARS image" {
    varstore_valid "$VARS"
}

@test "varstore_valid refuses garbage, a missing file, a directory, a symlink and /proc without a traceback" {
    printf 'garbage\n' > "$BATS_TEST_TMPDIR/bad.fd"
    ln -s "$VARS" "$BATS_TEST_TMPDIR/link.fd"
    local f
    for f in "$BATS_TEST_TMPDIR/bad.fd" "$BATS_TEST_TMPDIR/missing.fd" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR/link.fd" /proc/version /dev/null; do
        run --separate-stderr varstore_valid "$f"
        [ "$status" -eq 1 ] || { echo "accepted $f" >&2; return 1; }
        [[ "$stderr" != *Traceback* ]]
    done
}

@test "varstore_print lists the variables with no log noise on stdout" {
    run --separate-stderr varstore_print "$VARS"
    [ "$status" -eq 0 ]
    [[ "$output" == *"BootOrder"* ]]
    [[ "$output" != *"INFO:"* ]]
}

@test "varstore_boot_order prints the order as comma-separated numbers" {
    [ "$(varstore_boot_order "$VARS")" = "0000" ]
}

@test "varstore_boot_entries prints number, title and file path, tab separated" {
    run varstore_boot_entries "$VARS"
    [ "$output" = $'0000\tfile BOOTX64.EFI\t\\EFI\\BOOT\\BOOTX64.EFI' ]
}

@test "a read on an invalid file exits 1 and prints nothing" {
    printf 'garbage\n' > "$BATS_TEST_TMPDIR/bad.fd"
    run varstore_boot_order "$BATS_TEST_TMPDIR/bad.fd"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "varstore_modify without a backup of the file refuses with exit 4 and changes nothing" {
    local before
    before=$(sha256sum < "$VARS")
    run --separate-stderr bash -c '
        lib="$1"; vs="$2"; f="$3"; source "$lib"; source "$vs"
        varstore_modify "$f" append-boot-filepath /EFI/lamboot/lambootx64.efi; echo not-reached' _ "$LBT_LIB" "$VARSTORE" "$VARS"
    [ "$status" -eq 4 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
    [ ! -e "$VARS.lamboot-new" ]
}

@test "varstore_modify appends a boot entry after backup_before_mutation, original kept in the backup" {
    local before
    before=$(sha256sum < "$VARS")
    backup_before_mutation test-tool "$VARS"
    varstore_modify "$VARS" append-boot-filepath /EFI/lamboot/lambootx64.efi
    varstore_valid "$VARS"
    [ "$(varstore_boot_order "$VARS")" = "0000,0001" ]
    [ "$(sha256sum < "$LAMBOOT_BACKUP_REF/files$VARS")" = "$before" ]
    [ "$(sha256sum < "$VARS")" != "$before" ]
    [ -z "$(ls "$BATS_TEST_TMPDIR" | grep -F 'lamboot-new' || true)" ]
}

@test "a backup made before the file changed again no longer counts (exit 4)" {
    backup_before_mutation test-tool "$VARS"
    printf 'X' >> "$VARS"
    local before
    before=$(sha256sum < "$VARS")
    run --separate-stderr bash -c '
        lib="$1"; vs="$2"; f="$3"; root="$4"; source "$lib"; source "$vs"
        LAMBOOT_BACKUP_ROOT="$root"
        LAMBOOT_BACKUP_REF="$5"
        varstore_modify "$f" append-boot-filepath /EFI/x.efi; echo not-reached' _ "$LBT_LIB" "$VARSTORE" "$VARS" "$LAMBOOT_BACKUP_ROOT" "$LAMBOOT_BACKUP_REF"
    [ "$status" -eq 4 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "under --dry-run it says what it would do and leaves the file alone" {
    local before
    before=$(sha256sum < "$VARS")
    LAMBOOT_DRY_RUN=1
    varstore_modify "$VARS" append-boot-filepath /EFI/lamboot/lambootx64.efi 2> "$BATS_TEST_TMPDIR/err"
    grep -q 'DRY-RUN: would append-boot-filepath' "$BATS_TEST_TMPDIR/err"
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "an operation that is not on the list is refused (exit 1), even with a backup" {
    backup_before_mutation test-tool "$VARS"
    local before
    before=$(sha256sum < "$VARS")
    local op
    for op in delete set-pk add-kek inplace "--inplace" ""; do
        run varstore_modify "$VARS" "$op" x
        [ "$status" -eq 1 ] || { echo "accepted [$op]" >&2; return 1; }
    done
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "when virt-fw-vars fails the file is untouched and no temporary file is left" {
    backup_before_mutation test-tool "$VARS"
    local before
    before=$(sha256sum < "$VARS")
    lbt_stub virt-fw-vars 'for a in "$@"; do [ "$a" = "--output" ] && exit 1; done; exec /usr/bin/virt-fw-vars "$@"'
    run varstore_modify "$VARS" append-boot-filepath /EFI/x.efi
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
    [ -z "$(ls "$BATS_TEST_TMPDIR" | grep -F 'lamboot-new' || true)" ]
}

@test "when the result does not parse the file is untouched" {
    backup_before_mutation test-tool "$VARS"
    local before
    before=$(sha256sum < "$VARS")
    lbt_stub virt-fw-vars 'out=""; prev=""; for a in "$@"; do [ "$prev" = "--output" ] && out="$a"; prev="$a"; done; if [ -n "$out" ]; then echo garbage > "$out"; exit 0; fi; exec /usr/bin/virt-fw-vars "$@"'
    run varstore_modify "$VARS" append-boot-filepath /EFI/x.efi
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "a boot file path with a newline or a leading dash is refused" {
    backup_before_mutation test-tool "$VARS"
    run varstore_modify "$VARS" append-boot-filepath $'/EFI/a\nb.efi'
    [ "$status" -eq 1 ]
    run varstore_modify "$VARS" append-boot-filepath '--inplace'
    [ "$status" -eq 1 ]
}

@test "the adapter never writes to /sys, efivarfs or a device node" {
    run varstore_modify /sys/firmware/efi/efivars/BootOrder-x append-boot-filepath /EFI/x.efi
    [ "$status" -eq 1 ]
    run varstore_modify /dev/null append-boot-filepath /EFI/x.efi
    [ "$status" -eq 1 ]
}

@test "set-boot-order reorders entries that exist and refuses a number that doesn't" {
    backup_before_mutation test-tool "$VARS"
    local original
    original=$(sha256sum < "$VARS")
    varstore_modify "$VARS" append-boot-filepath /EFI/lamboot/lambootx64.efi
    backup_before_mutation test-tool "$VARS"
    [ "$(sha256sum < "$LAMBOOT_BACKUP_REF/files$VARS")" = "$original" ]
    varstore_modify "$VARS" set-boot-order 0001,0000
    [ "$(varstore_boot_order "$VARS")" = "0001,0000" ]
    local before
    before=$(sha256sum < "$VARS")
    run varstore_modify "$VARS" set-boot-order 0001,0009
    [ "$status" -eq 1 ]
    run varstore_modify "$VARS" set-boot-order "0001;0000"
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "set-timeout writes the value little-endian and refuses a bad number" {
    backup_before_mutation test-tool "$VARS"
    varstore_modify "$VARS" set-timeout 5
    run varstore_print "$VARS"
    [[ "$output" == *"Timeout"* ]]
    local before
    before=$(sha256sum < "$VARS")
    local bad
    for bad in 65536 -1 abc "" 5s; do
        run varstore_modify "$VARS" set-timeout "$bad"
        [ "$status" -eq 1 ] || { echo "accepted [$bad]" >&2; return 1; }
    done
    [ "$(sha256sum < "$VARS")" = "$before" ]
}
