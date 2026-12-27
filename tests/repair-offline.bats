#!/usr/bin/env bats
# Offline repair. T1-07: regenerating boot entries chrooted into the guest's
# root and ran the guest's /bin/sh and kernel-install as host root, with the
# host's /dev bound in (the lab planted a marker for it). T1-12: the offline
# NVRAM steps parsed an output format virt-fw-vars doesn't print, so an entry
# that existed was "missing", and three runs added three entries.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    export RH_OFFLINE_ESP="$BATS_TEST_TMPDIR/off/esp"
    export RH_OFFLINE_ROOT="$BATS_TEST_TMPDIR/off/root"
    mkdir -p "$RH_OFFLINE_ESP/EFI/LamBoot" "$RH_OFFLINE_ESP/EFI/BOOT" "$RH_OFFLINE_ESP/loader/entries" \
             "$RH_OFFLINE_ROOT/usr/lib/modules/6.1.0" "$RH_OFFLINE_ROOT/usr/bin" "$RH_OFFLINE_ROOT/bin" "$RH_OFFLINE_ROOT/etc"
    rh_fake_lamboot "$RH_OFFLINE_ESP/EFI/LamBoot/lambootx64.efi" v1
    rh_fake_shim "$RH_OFFLINE_ESP/EFI/BOOT/BOOTX64.EFI" X
    : > "$RH_OFFLINE_ROOT/usr/lib/modules/6.1.0/vmlinuz"
    MARKER="$BATS_TEST_TMPDIR/GUEST-CODE-RAN"
    printf '#!/bin/sh\ntouch "%s"\n' "$MARKER" > "$RH_OFFLINE_ROOT/usr/bin/kernel-install"
    printf '#!/bin/sh\ntouch "%s"\nexec /bin/sh "$@"\n' "$MARKER" > "$RH_OFFLINE_ROOT/bin/sh"
    chmod +x "$RH_OFFLINE_ROOT/usr/bin/kernel-install" "$RH_OFFLINE_ROOT/bin/sh"
    for c in chroot; do
        printf '#!/bin/bash\nprintf "%%s\\n" "chroot $*" >> "$STUB_LOG"\nexit 0\n' > "$BATS_TEST_TMPDIR/stubs/$c"
        chmod +x "$BATS_TEST_TMPDIR/stubs/$c"
    done
}

@test "missing boot entries offline with --regen writer: the guest's programs never run, and a guest the writer can't read is refused with exit 6" {
    rh_repair --auto --regen writer
    [ "$status" -eq 6 ]
    [ ! -e "$MARKER" ]
    [ -z "$(rh_calls '^chroot')" ]
    [ -z "$(rh_calls '^mount .*--bind')" ]
    [ -z "$(ls -A "$RH_OFFLINE_ESP/loader/entries")" ]
}

@test "the same on a preview: exit 6 from the engine, nothing written, nothing of the guest run" {
    rh_repair --dry-run --regen writer
    [ "$status" -eq 6 ]
    [ ! -e "$MARKER" ]
    [ -z "$(ls -A "$RH_OFFLINE_ESP/loader/entries")" ]
}

@test "--risk-limit safe leaves the step out and the run goes on" {
    rh_repair --auto --risk-limit safe
    [ "$status" -ne 6 ]
    [ ! -e "$MARKER" ]
}

@test "the tool no longer has a path to a host chroot" {
    ! grep -nE '^[^#]*(offline_chroot_run|offline_chroot_setup|chroot )' "$RH_REPAIR"
}

vars_copy() {
    [ -f /usr/share/OVMF/OVMF_VARS_4M.ms.fd ] || skip "no OVMF_VARS_4M.ms.fd on this host"
    lbt_need virt-fw-vars
    cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd "$BATS_TEST_TMPDIR/VARS.fd"
    printf 'title Debian\n' > "$RH_OFFLINE_ESP/loader/entries/debian.conf"
}

# Ubuntu's image has none: grep prints 0 then, and exits 1.
boot_entries() { virt-fw-vars --input "$1" --print | grep -c '^Boot[0-9A-F]\{4\} ' || true; }

@test "offline NVRAM: an entry that exists is seen, and three runs add one entry, not three" {
    vars_copy
    before=$(boot_entries "$BATS_TEST_TMPDIR/VARS.fd")
    for _ in 1 2 3; do
        rh_repair --auto --nvram "$BATS_TEST_TMPDIR/VARS.fd"
        [ "$status" -eq 0 ] || [ "$status" -eq 3 ]
    done
    [ "$(boot_entries "$BATS_TEST_TMPDIR/VARS.fd")" -eq $((before + 1)) ]
    virt-fw-vars --input "$BATS_TEST_TMPDIR/VARS.fd" --print | grep -qi 'lambootx64.efi'
}

@test "offline NVRAM: the VARS file is backed up first, byte for byte, and no temp file is left" {
    vars_copy
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/VARS.orig"
    rh_repair --auto --nvram "$BATS_TEST_TMPDIR/VARS.fd" --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    cmp "$dir/files$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/VARS.orig"
    ! cmp -s "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/VARS.orig"
    [ -z "$(ls "$BATS_TEST_TMPDIR" | grep 'lamboot-new' || true)" ]
}

# lamboot_entry_second: LamBoot's entry behind another one in BootOrder; sets f,
# lb and other.
lamboot_entry_second() {
    vars_copy
    rh_repair --auto --nvram "$BATS_TEST_TMPDIR/VARS.fd"
    f="$BATS_TEST_TMPDIR/VARS.fd"
    lb=$(virt-fw-vars --input "$f" --print | awk '/^Boot[0-9A-F]{4} .*lambootx64/ { print substr($1, 5, 4) }' | head -1)
    [ -n "$lb" ]
    virt-fw-vars --input "$f" --append-boot-filepath '/EFI/other/other.efi' --output "$f.2" 2>/dev/null
    other=$(virt-fw-vars --input "$f.2" --print | awk '/^Boot[0-9A-F]{4} .*other.efi/ { print substr($1, 5, 4) }' | head -1)
    [ -n "$other" ]
    le() { printf '%s%s' "${1:2:2}" "${1:0:2}" | tr 'A-F' 'a-f'; }
    printf '{"version":2,"variables":[{"name":"BootOrder","guid":"8be4df61-93ca-11d2-aa0d-00e098032b8c","attr":7,"data":"%s%s"}]}' "$(le "$other")" "$(le "$lb")" > "$BATS_TEST_TMPDIR/order.json"
    virt-fw-vars --input "$f.2" --set-json "$BATS_TEST_TMPDIR/order.json" --output "$f" 2>/dev/null
    [ "$(virt-fw-vars --input "$f" --print | awk -F'boot order: ' '/^BootOrder/ { print $2 }' | cut -d, -f1 | tr -d ' ' | tr 'a-f' 'A-F')" = "${other^^}" ]
}

# lamboot_in_db FILE: a certificate of LamBoot's name in the store's db.
lamboot_in_db() {
    lbt_need openssl
    openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=LamBoot Release Signing Key test' \
        -keyout "$BATS_TEST_TMPDIR/k.pem" -out "$BATS_TEST_TMPDIR/c.pem" 2>/dev/null
    virt-fw-vars --input "$1" --add-db 11111111-2222-3333-4444-555555555555 "$BATS_TEST_TMPDIR/c.pem" --output "$1.db" 2>/dev/null
    mv "$1.db" "$1"
}

@test "offline NVRAM: LamBoot not first in BootOrder is moved to the head" {
    lamboot_entry_second
    lamboot_in_db "$f"
    rh_repair --auto --nvram "$f"
    [ "$status" -eq 0 ]
    first=$(virt-fw-vars --input "$f" --print | awk -F'boot order: ' '/^BootOrder/ { print $2 }' | cut -d, -f1 | tr -d ' ')
    [ "${first^^}" = "${lb^^}" ]
    virt-fw-vars --input "$f" --print | grep -q 'other.efi'
}

@test "offline NVRAM: a symlink is refused and not followed" {
    vars_copy
    ln -s "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/link.fd"
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/VARS.orig"
    rh_repair --auto --nvram "$BATS_TEST_TMPDIR/link.fd" --json
    cmp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/VARS.orig"
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.offline.nvram_invalid")] | length == 1' >/dev/null
}

titles_of() { bash -c 'source "$1"; source "$2"; LAMBOOT_TOOL_NAME=t; varstore_boot_entries "$3" | cut -f2' _ "$RH_REPO/lib/lamboot-toolkit-lib.sh" "$RH_REPO/lib/lamboot-varstore.sh" "$1"; }

@test "offline NVRAM: the entry the repair adds is titled LamBoot, not virt-fw-vars' default" {
    vars_copy
    rh_repair --auto --nvram "$BATS_TEST_TMPDIR/VARS.fd"
    [ "$status" -eq 0 ]
    titles_of "$BATS_TEST_TMPDIR/VARS.fd" | grep -qx LamBoot
}

@test "offline NVRAM on a block device (a zvol): read from a copy, changed and written back in place, with the backup holding the image" {
    vars_copy
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/dev.img"
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/dev.orig"
    export RH_FAKE_BLOCK="$BATS_TEST_TMPDIR/dev.img"
    rm -f "$BATS_TEST_TMPDIR/stubs/dd"   # the write-back is a real dd, on a plain file standing in for the device
    rh_repair --auto --nvram "$RH_FAKE_BLOCK" --json
    [ "$status" -eq 0 ]
    ! cmp -s "$RH_FAKE_BLOCK" "$BATS_TEST_TMPDIR/dev.orig"
    titles_of "$RH_FAKE_BLOCK" | grep -qx LamBoot
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    cmp "$dir/files$RH_FAKE_BLOCK" "$BATS_TEST_TMPDIR/dev.orig"
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.offline.nvram_device")] | length == 1' >/dev/null
}

@test "offline NVRAM on a block device: three runs add one entry, and rollback writes the device back byte for byte" {
    vars_copy
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/dev.img"
    cp "$BATS_TEST_TMPDIR/VARS.fd" "$BATS_TEST_TMPDIR/dev.orig"
    export RH_FAKE_BLOCK="$BATS_TEST_TMPDIR/dev.img"
    rm -f "$BATS_TEST_TMPDIR/stubs/dd"
    before=$(titles_of "$RH_FAKE_BLOCK" | wc -l)
    for _ in 1 2 3; do rh_repair --auto --nvram "$RH_FAKE_BLOCK"; [ "$status" -eq 0 ] || [ "$status" -eq 3 ]; done
    [ "$(titles_of "$RH_FAKE_BLOCK" | wc -l)" -eq $((before + 1)) ]
    unset RH_OFFLINE_ESP RH_OFFLINE_ROOT
    run --separate-stderr bash -c 'timeout 30 bash "$1" "$2" rollback --yes </dev/null' _ "$RH_ASROOT" "$RH_REPAIR"
    [ "$status" -eq 0 ]
    cmp "$RH_FAKE_BLOCK" "$BATS_TEST_TMPDIR/dev.orig"
    [ -f "$RH_FAKE_BLOCK" ] && [ ! -L "$RH_FAKE_BLOCK" ]
}

@test "offline NVRAM: with Secure Boot on and no LamBoot certificate in db, LamBoot isn't moved first" {
    lamboot_entry_second
    rh_repair --auto --nvram "$f"
    [ "$(virt-fw-vars --input "$f" --print | awk -F'boot order: ' '/^BootOrder/ { print $2 }' | cut -d, -f1 | tr -d ' ' | tr 'a-f' 'A-F')" = "${other^^}" ]
    [[ "$output" == *"Secure Boot would refuse it"* ]]
}

@test "offline NVRAM: a store with keys that no VM has started with counts as Secure Boot on" {
    lamboot_entry_second
    virt-fw-vars --input "$f" --delete SecureBootEnable --output "$f.new" >/dev/null 2>&1
    mv "$f.new" "$f"
    rh_repair --auto --nvram "$f"
    [ "$(virt-fw-vars --input "$f" --print | awk -F'boot order: ' '/^BootOrder/ { print $2 }' | cut -d, -f1 | tr -d ' ' | tr 'a-f' 'A-F')" = "${other^^}" ]
    [[ "$output" == *"Secure Boot would refuse it"* ]]
}
