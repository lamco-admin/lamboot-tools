#!/usr/bin/env bats
# LamBoot on the ESP with no boot entry that starts it: lamboot-diagnose gives
# the answers lamboot-repair gives, on the same firmware listings.

load fixtures/small/repair-harness/helpers

GUID=11111111-2222-3333-4444-555555555555

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
    printf '#!/bin/bash\ncase " $* " in *" PARTUUID "*) echo %s ;; *" PKNAME "*) echo stubdisk ;; *" PARTN "*) echo 1 ;; esac\n' "$GUID" > "$BATS_TEST_TMPDIR/stubs/lsblk"
    nvram_firmware
    DIAG="$BATS_TEST_TMPDIR/diagnose-driver"
    grep -v '^main "\$@"$' "$RH_REPO/tools/lamboot-diagnose" > "$BATS_TEST_TMPDIR/diagnose.under-test"
    cat > "$DIAG" <<DRV
#!/bin/bash
source '$BATS_TEST_TMPDIR/diagnose.under-test'
detect_esp() { printf '%s' '$RH_ESP'; }
_efi_sysfs_dir() { printf '%s' '$BATS_TEST_TMPDIR'; }
_efivars_dir() { printf '%s' '$LAMBOOT_EFIVARS_DIR'; }
_unreadable_without_root() { return 1; }
main "\$@"
DRV
}

# found [ID]: "severity status" of diagnose's finding, empty when there is none.
found() {
    run --separate-stderr timeout 60 bash "$RH_ASROOT" "$DIAG" --json --category boot_entries
    printf '%s' "$output" | jq -r --arg id "${1:-boot_entries.lamboot_present}" '.findings[] | select(.id == $id) | "\(.severity) \(.status)"'
}
field() { printf '%s' "$output" | jq -r ".findings[] | select(.id == \"boot_entries.lamboot_present\") | $1"; }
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

@test "no entry starts the LamBoot on the ESP: a warning that names lamboot-repair" {
    found > "$BATS_TEST_TMPDIR/r"; found >/dev/null
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "warning fail" ] || { echo "$output" >&2; return 1; }
    [ "$(field .remediation.command)" = "sudo lamboot-repair --auto" ]
}

@test "lamboot-repair takes the finding's id, and after it the scan is satisfied" {
    rh_repair --finding boot_entries.lamboot_present --auto </dev/null
    [ "$status" -eq 0 ] || { echo "$output$stderr" >&2; return 1; }
    [[ "$(rh_calls '^efibootmgr --create')" == *'--label LamBoot'* ]]
    found > "$BATS_TEST_TMPDIR/r"
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "info pass" ]
}

@test "a LamBoot entry for another disk's partition doesn't count" {
    add_entry 0007 LamBoot '\EFI\LamBoot\shimx64.efi' 99999999-2222-3333-4444-555555555555
    found > "$BATS_TEST_TMPDIR/r"
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "warning fail" ]
}

@test "a system without LamBoot says nothing about an entry for it" {
    rm -r "$RH_ESP/EFI/LamBoot"
    found > "$BATS_TEST_TMPDIR/r"
    [ ! -s "$BATS_TEST_TMPDIR/r" ]
}

@test "a fallback that is LamBoot itself and comes first is information" {
    rm -r "$RH_ESP/EFI/debian"
    rm "$RH_ESP/EFI/LamBoot/shimx64.efi" "$RH_ESP/EFI/LamBoot/grubx64.efi" "$BOOT"/*
    cp "$RH_ESP/EFI/LamBoot/lambootx64.efi" "$BOOT/BOOTX64.EFI"
    rh_secure_boot off
    sed -i '/debian/d' "$NV/entries"
    found > "$BATS_TEST_TMPDIR/r"; found >/dev/null
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "info pass" ] || { echo "$output" >&2; return 1; }
    [[ "$(field .title)" == *"the fallback loader starts it"* ]]
}

@test "where Secure Boot would refuse LamBoot the warning names the enrollment" {
    export STUB_MOK=none
    found > "$BATS_TEST_TMPDIR/r"; found >/dev/null
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "warning fail" ]
    [[ "$(field .message)" == *"mokutil --import"*"MokManager"* ]]
    [[ "$(field .remediation.command)" == "sudo mokutil --import "*"/EFI/LamBoot/db.der" ]]
}

@test "a first place that repair held is reported once Secure Boot takes LamBoot" {
    STUB_MOK=none rh_repair --auto </dev/null
    STUB_MOK=none found >/dev/null
    STUB_MOK=none found > "$BATS_TEST_TMPDIR/r"
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "warning warn" ]
    found > "$BATS_TEST_TMPDIR/r"; found >/dev/null
    [ "$(cat "$BATS_TEST_TMPDIR/r")" = "warning fail" ]
    [[ "$(field .title)" == *"isn't first"* ]]
}

@test "an empty BootOrder names the command that sets it" {
    : > "$NV/order"
    [ "$(found boot_entries.bootorder)" = "warning warn" ]
    found boot_entries.bootorder >/dev/null
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "boot_entries.bootorder") | .remediation.action | join(" ")')" = lamboot-repair ]
}
