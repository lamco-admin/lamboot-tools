#!/usr/bin/env bats
# A boot entry for the LamBoot on the ESP when the firmware lists entries but
# none starts it.

load fixtures/small/repair-harness/helpers

GUID=11111111-2222-3333-4444-555555555555

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
    printf '#!/bin/bash\ncase " $* " in *" PARTUUID "*) echo %s ;; *" PKNAME "*) echo stubdisk ;; *" PARTN "*) echo 1 ;; esac\n' "$GUID" > "$BATS_TEST_TMPDIR/stubs/lsblk"
    nvram_firmware
}

# An efibootmgr that keeps its entries and prints them as version 18 does with
# -v: a tab, then the device path. --create puts the new entry at the head of
# BootOrder. It starts as OVMF does with empty variables and the fallback's own
# entry for the distribution.
nvram_firmware() {
    export NV="$BATS_TEST_TMPDIR/nv"
    mkdir -p "$NV"
    printf '0004,0000,0001\n' > "$NV/order"
    {
        printf 'Boot0000* UiApp\tFvVol(7cb8bdc9)/FvFile(462caa21)\n'
        printf 'Boot0001* UEFI QEMU HARDDISK\tPciRoot(0x0)/Pci(0x5,0x0)/SCSI(0,0){auto_created_boot_option}\n'
        printf 'Boot0004* debian\tHD(1,GPT,%s,0x800,0x100000)/\\EFI\\debian\\shimx64.efi\n' "$GUID"
    } > "$NV/entries"
    cat > "$BATS_TEST_TMPDIR/stubs/efibootmgr" <<'STUB'
#!/bin/bash
printf '%s\n' "efibootmgr $*" >> "$STUB_LOG"
show() {
    printf 'BootCurrent: 0004\n'
    [[ -s "$NV/order" ]] && printf 'BootOrder: %s\n' "$(cat "$NV/order")"
    if [[ "$1" == -v ]]; then cat "$NV/entries"; else cut -f1 "$NV/entries"; fi
}
case "$1" in
    --create)
        while (($#)); do case "$1" in --loader) loader="$2"; shift ;; esac; shift; done
        printf 'Boot0002* LamBoot\tHD(1,GPT,%s,0x800,0x100000)/%s\n' 11111111-2222-3333-4444-555555555555 "$loader" >> "$NV/entries"
        o=$(cat "$NV/order"); printf '0002%s\n' "${o:+,$o}" > "$NV/order" ;;
    --bootorder) printf '%s\n' "$2" > "$NV/order" ;;
    *) show "$1" ;;
esac
STUB
    chmod +x "$BATS_TEST_TMPDIR/stubs/efibootmgr"
}

add_entry() { printf 'Boot%s* %s\tHD(1,GPT,%s,0x800,0x100000)/%s\n' "$1" "$2" "${4:-$GUID}" "$3" >> "$NV/entries"; }
order() { cat "$NV/order"; }

@test "entries but none for LamBoot: one is created with shim, first, and the others stay" {
    rh_repair --auto --json </dev/null
    [ "$status" -eq 0 ]
    [[ "$(rh_calls '^efibootmgr --create')" == *'--loader \EFI\LamBoot\shimx64.efi --label LamBoot'* ]]
    [ "$(order)" = 0002,0004,0000,0001 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "repair.nvram.lamboot_entry") | .status == "pass" and (.title | startswith("Repaired: "))' >/dev/null
    printf '%s' "$output" | jq -e '.summary.status == "pass" and .exit_code == 0' >/dev/null
}

@test "a second run finds the entry and changes nothing" {
    rh_repair --auto </dev/null
    : > "$STUB_LOG"
    rh_repair --auto </dev/null
    [ "$status" -eq 3 ]
    [ -z "$(rh_calls '^efibootmgr --(create|bootorder)')" ]
}

@test "an entry that starts LamBoot under another name is enough" {
    add_entry 0007 'My boot' '\EFI\LamBoot\shimx64.efi'
    rh_repair --auto </dev/null
    [ "$status" -eq 3 ]
    [ -z "$(rh_calls '^efibootmgr --create')" ]
}

@test "a LamBoot entry for another disk's partition doesn't count" {
    add_entry 0007 LamBoot '\EFI\LamBoot\shimx64.efi' 99999999-2222-3333-4444-555555555555
    rh_repair --auto </dev/null
    [ -n "$(rh_calls '^efibootmgr --create')" ]
}

@test "a system without LamBoot gets no entry" {
    rm -r "$RH_ESP/EFI/LamBoot"
    rh_repair --auto </dev/null
    [ "$status" -eq 3 ]
    [ -z "$(rh_calls '^efibootmgr --create')" ]
}

@test "without the shim chain and Secure Boot off the entry names LamBoot itself" {
    rm "$RH_ESP/EFI/LamBoot/shimx64.efi" "$RH_ESP/EFI/LamBoot/grubx64.efi"
    rh_secure_boot off
    rh_repair --auto </dev/null
    [[ "$(rh_calls '^efibootmgr --create')" == *'--loader \EFI\LamBoot\lambootx64.efi '* ]]
}

@test "with --no-make-default on record the new entry goes last" {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    : > "$LAMBOOT_ETC_ROOT/etc/lamboot/no-make-default"
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(order)" = 0004,0000,0001,0002 ]
}

@test "a fallback that is LamBoot itself and comes first needs no entry, and the run says so" {
    rm -r "$RH_ESP/EFI/debian"
    rm "$RH_ESP/EFI/LamBoot/shimx64.efi" "$RH_ESP/EFI/LamBoot/grubx64.efi" "$BOOT"/*
    cp "$RH_ESP/EFI/LamBoot/lambootx64.efi" "$BOOT/BOOTX64.EFI"
    rh_secure_boot off
    sed -i '/debian/d' "$NV/entries"
    rh_repair --auto --json </dev/null
    [ "$status" -eq 3 ]
    [ -z "$(rh_calls '^efibootmgr --create')" ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "repair.nvram.lamboot_entry") | .status == "pass"' >/dev/null
}

# ── Secure Boot on and the certificate neither enrolled nor in db ────────

guarded() {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    GUARD="$LAMBOOT_ETC_ROOT/etc/lamboot/bootorder-guard.conf"
    NODEF="$LAMBOOT_ETC_ROOT/etc/lamboot/no-make-default"
    printf 'LABEL=LamBoot\n' > "$GUARD"
}

@test "untrusted: the entry goes last, the guard is held, the run says how to enroll; a second run moves nothing" {
    guarded
    export STUB_MOK=none
    rh_repair --auto --json </dev/null
    [ "$status" -eq 0 ]
    [ "$(order)" = 0004,0000,0001,0002 ]
    [ ! -e "$GUARD" ] && [ -e "$GUARD.held" ] && [ -e "$NODEF" ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "repair.nvram.lamboot_not_first") | .status == "warn" and (.message | contains("mokutil --import") and contains("MokManager"))' >/dev/null
    printf '%s' "$output" | jq -e '.summary.status == "warn"' >/dev/null
    rh_repair --auto </dev/null
    [ "$status" -eq 3 ]
    [ "$(order)" = 0004,0000,0001,0002 ]
    [[ "$output" == *"Secure Boot would refuse it"* ]]
}

@test "after the enrollment the next run puts LamBoot first and puts the guard back" {
    guarded
    STUB_MOK=none rh_repair --auto </dev/null
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(order)" = 0002,0004,0000,0001 ]
    [ -e "$GUARD" ] && [ ! -e "$GUARD.held" ] && [ ! -e "$NODEF" ]
    [[ "$output" == *"status: pass | exit code: 0"* ]]
}

@test "another default chosen since is left alone" {
    guarded
    STUB_MOK=none rh_repair --auto </dev/null
    printf '0001,0004,0000,0002\n' > "$NV/order"
    rh_repair --auto </dev/null
    [ "$status" -eq 3 ]
    [ "$(order)" = 0001,0004,0000,0002 ]
}

@test "--no-make-default from before the hold stays after the enrollment" {
    guarded
    : > "$NODEF"
    STUB_MOK=none rh_repair --auto </dev/null
    rh_repair --auto </dev/null
    [ "$(order)" = 0004,0000,0001,0002 ]
    [ -e "$NODEF" ]
}

@test "a mokutil that fails counts as not enrolled" {
    STUB_MOK=fail rh_repair --auto </dev/null
    [ "$(order)" = 0004,0000,0001,0002 ]
}

@test "a waiting enrollment request doesn't count, and the run says it is waiting" {
    STUB_MOK=new rh_repair --auto </dev/null
    [ "$(order)" = 0004,0000,0001,0002 ]
    [[ "$output" == *"The enrollment request is waiting"* ]]
}

@test "a certificate in db is enough" {
    STUB_MOK=none STUB_DB=lamboot rh_repair --auto </dev/null
    [ "$(order)" = 0002,0004,0000,0001 ]
}

@test "Secure Boot off: the certificate doesn't matter" {
    rh_secure_boot off
    STUB_MOK=none rh_repair --auto </dev/null
    [ "$(order)" = 0002,0004,0000,0001 ]
}

@test "no entries at all and untrusted: none is created, and the run doesn't end healthy" {
    : > "$NV/entries"; : > "$NV/order"
    STUB_MOK=none rh_repair --auto </dev/null
    [ "$status" -eq 2 ]
    [ -z "$(rh_calls '^efibootmgr --create')" ]
    [[ "$output" == *"Secure Boot would refuse it"* ]]
}

@test "a --no-make-default asked for after the hold is the person's: the enrollment lifts nothing" {
    guarded
    STUB_MOK=none rh_repair --auto </dev/null
    # lamboot-install --no-make-default writes an empty marker.
    : > "$NODEF"
    rh_repair --auto </dev/null
    [ "$(order)" = 0004,0000,0001,0002 ]
    [ -e "$NODEF" ]
}

@test "rollback of the hold puts the guard back and takes the marker away" {
    guarded
    STUB_MOK=none rh_repair --auto </dev/null
    rh_repair rollback --yes </dev/null
    [ "$status" -eq 0 ]
    [ -e "$GUARD" ] && [ ! -e "$GUARD.held" ] && [ ! -e "$NODEF" ]
}

@test "rollback of the second run puts the hold back as it was" {
    guarded
    STUB_MOK=none rh_repair --auto </dev/null
    sleep 1
    rh_repair --auto </dev/null
    rh_repair rollback --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$GUARD" ] && [ -e "$GUARD.held" ] && grep -qx 'held by lamboot-repair' "$NODEF"
}
