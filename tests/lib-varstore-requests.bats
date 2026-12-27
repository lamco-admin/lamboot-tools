#!/usr/bin/env bats
# What the tools asked of the varstore adapter: read one variable, give an
# appended entry a title, add an entry with its original number and title,
# change a store on a device node, and enroll a db certificate. The real
# virt-fw-vars runs on a copy of the host's OVMF_VARS template; the "device" is
# a regular file that a seam calls a block device.

load support/helpers

VARSTORE="$BATS_TEST_DIRNAME/../lib/lamboot-varstore.sh"
OVMF_VARS="/usr/share/OVMF/OVMF_VARS_4M.fd"
GLOBAL=8be4df61-93ca-11d2-aa0d-00e098032b8c

setup() {
    lbt_isolate_env
    lbt_need virt-fw-vars
    lbt_need python3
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
    DEV="$BATS_TEST_TMPDIR/zvol.img"
    _lamboot_is_block() { [[ "$1" == "$DEV" ]]; }
}

# ── varstore_variable ─────────────────────────────────────────────────────

@test "varstore_variable prints the data of one variable as hex" {
    [ "$(varstore_variable "$VARS" BootOrder $GLOBAL)" = "0000" ]
}

@test "varstore_variable matches the GUID without regard to case" {
    [ "$(varstore_variable "$VARS" BootOrder "${GLOBAL^^}")" = "0000" ]
}

@test "varstore_variable reads a variable under another GUID, a LamBoot one" {
    local g=4c414d42-4f4f-5400-0000-000000000001
    printf '{"version":2,"variables":[{"name":"LamBootState","guid":"%s","attr":7,"data":"02"}]}\n' "$g" > "$BATS_TEST_TMPDIR/set.json"
    virt-fw-vars -i "$VARS" --set-json "$BATS_TEST_TMPDIR/set.json" -o "$VARS.new" 2>/dev/null
    mv "$VARS.new" "$VARS"
    [ "$(varstore_variable "$VARS" LamBootState "$g")" = "02" ]
    run varstore_variable "$VARS" LamBootState $GLOBAL
    [ "$status" -eq 1 ]
}

@test "varstore_variable fails with no output for a missing variable, a bad name, a bad GUID and a bad file" {
    local args
    for args in "NoSuchVar $GLOBAL" "Boot;Order $GLOBAL" "BootOrder not-a-guid" "BootOrder"; do
        # shellcheck disable=SC2086
        run varstore_variable "$VARS" $args
        [ "$status" -eq 1 ] || { echo "accepted [$args]" >&2; return 1; }
        [ -z "$output" ]
    done
    printf 'garbage\n' > "$BATS_TEST_TMPDIR/bad.fd"
    run varstore_variable "$BATS_TEST_TMPDIR/bad.fd" BootOrder $GLOBAL
    [ "$status" -eq 1 ]
}

@test "varstore_variable leaves no temporary file behind" {
    varstore_variable "$VARS" BootOrder $GLOBAL >/dev/null
    [ -z "$(find "$TMPDIR" -name '*varstore*' 2>/dev/null)" ]
}

# ── a title on an appended entry ──────────────────────────────────────────

@test "append-boot-filepath with a title gives the entry that title" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" append-boot-filepath /EFI/LamBoot/lambootx64.efi "LamBoot"
    run varstore_boot_entries "$VARS"
    [[ "$output" == *$'0001\tLamBoot\t\\EFI\\LamBoot\\lambootx64.efi'* ]]
    [ "$(varstore_boot_order "$VARS")" = "0000,0001" ]
}

@test "a title with a non-ASCII character is kept" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" append-boot-filepath /EFI/x/x.efi "Ubuntu Köln"
    run varstore_boot_entries "$VARS"
    [[ "$output" == *$'\tUbuntu Köln\t'* ]]
}

@test "append-boot-filepath without a title keeps virt-fw-vars' own title" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" append-boot-filepath /EFI/LamBoot/lambootx64.efi
    run varstore_boot_entries "$VARS"
    [[ "$output" == *$'0001\tfile lambootx64.efi\t'* ]]
}

@test "an unusable title is refused and the store is untouched" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    local before bad
    before=$(sha256sum < "$VARS")
    for bad in "" $'two\nlines' "$(printf 'x%.0s' $(seq 1 101))"; do
        run varstore_modify "$VARS" append-boot-filepath /EFI/x.efi "$bad"
        [ "$status" -eq 1 ] || { echo "accepted a bad title" >&2; return 1; }
    done
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

# ── an entry with its original number ─────────────────────────────────────

@test "add-boot-entry adds Boot0003 with its title and path and leaves BootOrder alone" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" add-boot-entry 0003 debian '\EFI\debian\shimx64.efi'
    run varstore_boot_entries "$VARS"
    [[ "$output" == *$'0003\tdebian\t\\EFI\\debian\\shimx64.efi'* ]]
    [ "$(varstore_boot_order "$VARS")" = "0000" ]
}

@test "add-boot-entry takes a path with forward slashes and a lowercase number" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" add-boot-entry 00ab "Windows Boot Manager" /EFI/Microsoft/Boot/bootmgfw.efi
    run varstore_boot_entries "$VARS"
    [[ "$output" == *$'00AB\tWindows Boot Manager\t\\EFI\\Microsoft\\Boot\\bootmgfw.efi'* ]]
}

@test "an entry added that way can be put in the order with set-boot-order" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_modify "$VARS" add-boot-entry 0003 debian '\EFI\debian\shimx64.efi'
    varstore_modify "$VARS" set-boot-order 0003,0000
    [ "$(varstore_boot_order "$VARS")" = "0003,0000" ]
}

@test "add-boot-entry refuses a number that is already an entry" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    local before
    before=$(sha256sum < "$VARS")
    run varstore_modify "$VARS" add-boot-entry 0000 debian '\EFI\debian\shimx64.efi'
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "add-boot-entry refuses a bad number, an empty title and a relative path" {
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    local before
    before=$(sha256sum < "$VARS")
    run varstore_modify "$VARS" add-boot-entry 03 debian /EFI/x.efi
    [ "$status" -eq 1 ]
    run varstore_modify "$VARS" add-boot-entry 0003 "" /EFI/x.efi
    [ "$status" -eq 1 ]
    run varstore_modify "$VARS" add-boot-entry 0003 debian EFI/x.efi
    [ "$status" -eq 1 ]
    run varstore_modify "$VARS" add-boot-entry 0003 debian
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$VARS")" = "$before" ]
}

@test "add-boot-entry without a backup refuses with exit 4" {
    run bash -c 'source "$1"; source "$2"; varstore_modify "$3" add-boot-entry 0003 debian /EFI/x.efi' _ "$LBT_LIB" "$VARSTORE" "$VARS"
    [ "$status" -eq 4 ]
}

# ── a device node ─────────────────────────────────────────────────────────

make_device() {
    cp "$VARS" "$DEV"
    truncate -s 1M "$DEV"
}

@test "backup_before_mutation --device saves the device as an image under its real name" {
    make_device
    backup_before_mutation test-tool --device "$DEV" 2>/dev/null
    cmp "$DEV" "$LAMBOOT_BACKUP_REF/files$(realpath "$DEV")"
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
}

@test "a device bigger than 64 MiB is refused as an image, with exit 4 and no directory left" {
    truncate -s 70M "$DEV"
    run bash -c 'source "$1"; D="$2"; _lamboot_is_block() { [[ "$1" == "$D" ]]; }; backup_before_mutation test-tool --device "$D"' _ "$LBT_LIB" "$DEV"
    [ "$status" -eq 4 ]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "--device on something that isn't a block device is refused with exit 4" {
    : > "$BATS_TEST_TMPDIR/plain"
    run bash -c 'source "$1"; backup_before_mutation test-tool --device "$2"' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/plain"
    [ "$status" -eq 4 ]
}

@test "varstore_modify on a device changes the store, keeps the size and the tail, and leaves nothing behind" {
    make_device
    local tail_before
    tail_before=$(tail -c +540673 "$DEV" | sha256sum)
    backup_before_mutation test-tool --device "$DEV" 2>/dev/null
    varstore_modify "$DEV" set-timeout 7
    [ "$(stat -c %s "$DEV")" = "1048576" ]
    [ "$(tail -c +540673 "$DEV" | sha256sum)" = "$tail_before" ]
    head -c 540672 "$DEV" > "$BATS_TEST_TMPDIR/out.fd"
    [ "$(varstore_variable "$BATS_TEST_TMPDIR/out.fd" Timeout $GLOBAL)" = "0700" ]
    [ -z "$(ls "$BATS_TEST_TMPDIR" | grep -F 'lamboot-new' || true)" ]
}

@test "a device change can be chained with a second one in the same run" {
    make_device
    backup_before_mutation test-tool --device "$DEV" 2>/dev/null
    varstore_modify "$DEV" add-boot-entry 0003 debian '\EFI\debian\shimx64.efi'
    varstore_modify "$DEV" set-boot-order 0003,0000
    head -c 540672 "$DEV" > "$BATS_TEST_TMPDIR/out.fd"
    [ "$(varstore_boot_order "$BATS_TEST_TMPDIR/out.fd")" = "0003,0000" ]
}

@test "a device with no backup is refused with exit 4 and untouched" {
    make_device
    local before
    before=$(sha256sum < "$DEV")
    run bash -c 'source "$1"; source "$2"; D="$3"; _lamboot_is_block() { [[ "$1" == "$D" ]]; }; varstore_modify "$D" set-timeout 7' _ "$LBT_LIB" "$VARSTORE" "$DEV"
    [ "$status" -eq 4 ]
    [ "$(sha256sum < "$DEV")" = "$before" ]
}

@test "a device that changed since its backup is refused with exit 4" {
    make_device
    backup_before_mutation test-tool --device "$DEV" 2>/dev/null
    printf 'X' | dd of="$DEV" bs=1 seek=900000 conv=notrunc status=none
    local before
    before=$(sha256sum < "$DEV")
    run bash -c 'source "$1"; source "$2"; D="$3"; _lamboot_is_block() { [[ "$1" == "$D" ]]; }; LAMBOOT_BACKUP_REF="$4"; varstore_modify "$D" set-timeout 7' _ "$LBT_LIB" "$VARSTORE" "$DEV" "$LAMBOOT_BACKUP_REF"
    [ "$status" -eq 4 ]
    [ "$(sha256sum < "$DEV")" = "$before" ]
}

@test "a device whose store can't be changed stays as it was" {
    make_device
    backup_before_mutation test-tool --device "$DEV" 2>/dev/null
    local before
    before=$(sha256sum < "$DEV")
    lbt_stub virt-fw-vars 'for a in "$@"; do [ "$a" = "--output" ] && exit 1; done; exec /usr/bin/virt-fw-vars "$@"'
    run varstore_modify "$DEV" set-timeout 7
    [ "$status" -eq 1 ]
    [ "$(sha256sum < "$DEV")" = "$before" ]
}

@test "under --dry-run a device is left alone" {
    make_device
    local before
    before=$(sha256sum < "$DEV")
    LAMBOOT_DRY_RUN=1
    varstore_modify "$DEV" set-timeout 7 2> "$BATS_TEST_TMPDIR/err"
    grep -q 'DRY-RUN: would set-timeout' "$BATS_TEST_TMPDIR/err"
    [ "$(sha256sum < "$DEV")" = "$before" ]
}

# ── varstore_add_db ───────────────────────────────────────────────────────

make_cert() {
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.pem" -out "$BATS_TEST_TMPDIR/c.pem" -subj /CN=lbtest -days 2 2>/dev/null
}

@test "varstore_add_db builds a new store from a template with the certificate in db" {
    lbt_need openssl
    make_cert
    varstore_add_db "$OVMF_VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/built.fd"
    varstore_valid "$BATS_TEST_TMPDIR/built.fd"
    local db
    db=$(varstore_variable "$BATS_TEST_TMPDIR/built.fd" db d719b2cb-3d3a-4596-a3bc-dad00e67656f)
    [[ "$db" == *424d414c4f4f0054* ]]
    [ ! -e "$BATS_TEST_TMPDIR/.built.fd.lamboot-new.$$" ]
}

@test "varstore_add_db replaces an existing output only when the result parses" {
    lbt_need openssl
    make_cert
    printf 'old\n' > "$BATS_TEST_TMPDIR/built.fd"
    lbt_stub virt-fw-vars 'out=""; prev=""; for a in "$@"; do [ "$prev" = "--output" ] && out="$a"; prev="$a"; done; if [ -n "$out" ] && printf %s "$*" | grep -q add-db; then echo garbage > "$out"; exit 0; fi; exec /usr/bin/virt-fw-vars "$@"'
    run varstore_add_db "$OVMF_VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/built.fd"
    [ "$status" -eq 1 ]
    [ "$(cat "$BATS_TEST_TMPDIR/built.fd")" = "old" ]
}

@test "varstore_add_db accepts a template that is a symlink, because it only reads it" {
    lbt_need openssl
    make_cert
    ln -s "$OVMF_VARS" "$BATS_TEST_TMPDIR/tpl.fd"
    varstore_add_db "$BATS_TEST_TMPDIR/tpl.fd" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/built.fd"
    varstore_valid "$BATS_TEST_TMPDIR/built.fd"
}

@test "varstore_add_db refuses a bad GUID, a missing certificate and a symlink output" {
    lbt_need openssl
    make_cert
    run varstore_add_db "$OVMF_VARS" nope "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/b.fd"
    [ "$status" -eq 1 ]
    run varstore_add_db "$OVMF_VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/none.pem" "$BATS_TEST_TMPDIR/b.fd"
    [ "$status" -eq 1 ]
    ln -s "$BATS_TEST_TMPDIR/elsewhere" "$BATS_TEST_TMPDIR/link.fd"
    run varstore_add_db "$OVMF_VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/link.fd"
    [ "$status" -eq 1 ]
    [ ! -e "$BATS_TEST_TMPDIR/elsewhere" ]
}

@test "varstore_add_db without an output changes the file in place, and only after a backup" {
    lbt_need openssl
    make_cert
    run bash -c 'source "$1"; source "$2"; varstore_add_db "$3" 4c414d42-4f4f-5400-0000-000000000001 "$4"' _ "$LBT_LIB" "$VARSTORE" "$VARS" "$BATS_TEST_TMPDIR/c.pem"
    [ "$status" -eq 4 ]
    backup_before_mutation test-tool "$VARS" 2>/dev/null
    varstore_add_db "$VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem"
    [[ "$(varstore_variable "$VARS" db d719b2cb-3d3a-4596-a3bc-dad00e67656f)" == *424d414c4f4f0054* ]]
}

@test "varstore_add_db under --dry-run writes nothing" {
    lbt_need openssl
    make_cert
    LAMBOOT_DRY_RUN=1
    varstore_add_db "$OVMF_VARS" 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/c.pem" "$BATS_TEST_TMPDIR/built.fd" 2>/dev/null
    [ ! -e "$BATS_TEST_TMPDIR/built.fd" ]
}

# ── a volume that is a regular file is written where it is ──────────────────

@test "varstore_modify --in-place changes a regular file and keeps it the same file" {
    # setup has loaded the libraries and checked for virt-fw-vars and the template.
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/inplace-backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
    local vol="$BATS_TEST_TMPDIR/vol.raw" inode size
    cp "$OVMF_VARS" "$vol"
    inode=$(stat -c %i "$vol"); size=$(stat -c %s "$vol")
    backup_before_mutation test "$vol"
    varstore_modify --in-place "$vol" add-boot-entry 0007 vol '\EFI\BOOT\BOOTX64.EFI'
    [ "$(stat -c %i "$vol")" = "$inode" ]
    [ "$(stat -c %s "$vol")" = "$size" ]
    varstore_boot_entries "$vol" | grep -q '^0007'
    [ "$(ls "$BATS_TEST_TMPDIR" | grep -c '^vol.raw')" = 1 ]
}
