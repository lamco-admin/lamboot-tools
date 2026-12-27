#!/usr/bin/env bats
# lamboot-backup --vars-file: the offline form on an OVMF_VARS image, through
# lib/lamboot-varstore.sh. 0.9.2 called virt-fw-vars options that don't exist
# (--output json wrote a file named "json", --set-var was never an option), so
# the offline save failed and the offline restore could only copy the file (T1-13).

load fixtures/small/backup-harness/helpers

OVMF_VARS="/usr/share/OVMF/OVMF_VARS_4M.fd"

setup() {
    backup_setup
    backup_require_jq
    lbt_need virt-fw-vars
    [ -f "$OVMF_VARS" ] || skip "no OVMF_VARS template on this host"
    VARS="$BATS_TEST_TMPDIR/vm.fd"
    cp "$OVMF_VARS" "$VARS"
    virt-fw-vars -i "$VARS" --append-boot-filepath /EFI/BOOT/BOOTX64.EFI -o "$VARS.1" >/dev/null 2>&1
    virt-fw-vars -i "$VARS.1" --append-boot-filepath /EFI/LamBoot/lambootx64.efi -o "$VARS.2" >/dev/null 2>&1
    set_var "$VARS.2" Timeout 0300 "$VARS"
    SNAP="$BATS_TEST_TMPDIR/vm.json"
}

# set_var FILE NAME HEX OUT: set one EFI global variable through virt-fw-vars.
set_var() {
    printf '{"version":2,"variables":[{"name":"%s","guid":"8be4df61-93ca-11d2-aa0d-00e098032b8c","attr":7,"data":"%s"}]}\n' "$2" "$3" > "$BATS_TEST_TMPDIR/v.json"
    virt-fw-vars -i "$1" --set-json "$BATS_TEST_TMPDIR/v.json" -o "$4" >/dev/null 2>&1
}
order_of() { virt-fw-vars -i "$1" --print 2>/dev/null | awk -F'boot order: ' '/^BootOrder/ { print $2 }'; }
timeout_of() { virt-fw-vars -i "$1" --print 2>/dev/null | awk '/^Timeout/ { print $NF }'; }

@test "save --vars-file reads the boot order, entries and timeout (T1-13: no file named json)" {
    cd "$BATS_TEST_TMPDIR"
    backup_run save "$SNAP" --vars-file "$VARS"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/json" ]
    [ "$(jq -r .source "$SNAP")" = "offline" ]
    [ "$(jq -r .nvram.boot_order "$SNAP")" = "0000,0001" ]
    [ "$(jq -r .nvram.timeout_seconds "$SNAP")" = "3" ]
    [ "$(jq -r '.entries | length' "$SNAP")" = "2" ]
    [ "$(jq -r '.entries[1].loader_path' "$SNAP")" = '\EFI\LamBoot\lambootx64.efi' ]
    jq -e '.vars_file | endswith("vm.fd")' "$SNAP" >/dev/null
}

# set_var_guid FILE NAME GUID HEX OUT: set one variable under any vendor GUID.
set_var_guid() {
    printf '{"version":2,"variables":[{"name":"%s","guid":"%s","attr":7,"data":"%s"}]}\n' "$2" "$3" "$4" > "$BATS_TEST_TMPDIR/v.json"
    virt-fw-vars -i "$1" --set-json "$BATS_TEST_TMPDIR/v.json" -o "$5" >/dev/null 2>&1
}

@test "an offline snapshot says what it can't know, not a guess, when the store lacks the variables" {
    backup_run save "$SNAP" --vars-file "$VARS"
    [ "$(jq -r .nvram.secure_boot_enabled "$SNAP")" = "null" ]
    [ "$(jq -r .nvram.setup_mode "$SNAP")" = "null" ]
    [ "$(jq -r .lamboot_nvram "$SNAP")" = "null" ]
}

@test "an offline snapshot records Secure Boot, Setup Mode and the LamBoot state from the store (varstore_variable)" {
    local g=8be4df61-93ca-11d2-aa0d-00e098032b8c l=4c414d42-4f4f-5400-0000-000000000001
    set_var_guid "$VARS" SecureBoot "$g" 01 "$BATS_TEST_TMPDIR/a.fd"
    set_var_guid "$BATS_TEST_TMPDIR/a.fd" SetupMode "$g" 00 "$BATS_TEST_TMPDIR/b.fd"
    set_var_guid "$BATS_TEST_TMPDIR/b.fd" LamBootState "$l" 02 "$BATS_TEST_TMPDIR/c.fd"
    set_var_guid "$BATS_TEST_TMPDIR/c.fd" LamBootCrashCount "$l" 01 "$BATS_TEST_TMPDIR/d.fd"
    backup_run save "$SNAP" --vars-file "$BATS_TEST_TMPDIR/d.fd"
    [ "$status" -eq 0 ]
    [ "$(jq -r .nvram.secure_boot_enabled "$SNAP")" = "true" ]
    [ "$(jq -r .nvram.setup_mode "$SNAP")" = "false" ]
    [ "$(jq -r .lamboot_nvram.state "$SNAP")" = "BootedOK" ]
    [ "$(jq -r .lamboot_nvram.state_code "$SNAP")" = "2" ]
    [ "$(jq -r .lamboot_nvram.crash_counter "$SNAP")" = "1" ]
}

@test "an offline snapshot of a store with Secure Boot off says false, not null" {
    local g=8be4df61-93ca-11d2-aa0d-00e098032b8c
    set_var_guid "$VARS" SecureBoot "$g" 00 "$BATS_TEST_TMPDIR/a.fd"
    backup_run save "$SNAP" --vars-file "$BATS_TEST_TMPDIR/a.fd"
    [ "$(jq -r .nvram.secure_boot_enabled "$SNAP")" = "false" ]
}

@test "the offline form never calls efibootmgr and works on a BIOS host" {
    export BK_FIRMWARE=bios
    backup_run save "$SNAP" --vars-file "$VARS"
    [ "$status" -eq 0 ]
    ! grep -q '^efibootmgr' "$STUB_LOG"
}

@test "save --vars-file refuses a file virt-fw-vars can't read, without a traceback" {
    printf 'garbage\n' > "$BATS_TEST_TMPDIR/bad.fd"
    backup_run save "$SNAP" --vars-file "$BATS_TEST_TMPDIR/bad.fd"
    [ "$status" -eq 1 ]
    [[ "$stderr$output" != *Traceback* ]]
    ln -s "$VARS" "$BATS_TEST_TMPDIR/link.fd"
    backup_run save "$SNAP" --vars-file "$BATS_TEST_TMPDIR/link.fd"
    [ "$status" -eq 1 ]
}

@test "restore --vars-file --dry-run copies nothing and writes nothing (T1-13, T1-08)" {
    backup_run save "$SNAP" --vars-file "$VARS"
    set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/dmg.fd"
    before=$(sha256sum < "$BATS_TEST_TMPDIR/dmg.fd")
    ls "$BATS_TEST_TMPDIR" | grep -v -e separate-stderr -e ls-before > "$BATS_TEST_TMPDIR/ls-before"
    backup_run restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd" --dry-run
    [ "$(sha256sum < "$BATS_TEST_TMPDIR/dmg.fd")" = "$before" ]
    ls "$BATS_TEST_TMPDIR" | grep -v -e separate-stderr -e ls-before | diff - "$BATS_TEST_TMPDIR/ls-before"
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
    [[ "$output$stderr" == *"Dry run"* ]]
    [[ "$output$stderr" != *"Restored"* ]]
}

@test "restore --vars-file puts the boot order and timeout back, keeping the original file" {
    backup_run save "$SNAP" --vars-file "$VARS"
    set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/a.fd"
    set_var "$BATS_TEST_TMPDIR/a.fd" Timeout 0900 "$BATS_TEST_TMPDIR/dmg.fd"
    [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd")" = "0001,0000" ] || [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd")" = "0001, 0000" ]
    cp "$BATS_TEST_TMPDIR/dmg.fd" "$BATS_TEST_TMPDIR/dmg.orig"
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd"
    [ "$status" -eq 0 ]
    [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd" | tr -d ' ')" = "0000,0001" ]
    [ "$(timeout_of "$BATS_TEST_TMPDIR/dmg.fd")" = "0x0003" ]
    local d
    d=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-* | head -1)
    cmp "$d/files$(realpath "$BATS_TEST_TMPDIR")/dmg.fd" "$BATS_TEST_TMPDIR/dmg.orig"
    [ -f "$d/SUCCESS.flag" ]
    ! grep -q '^efibootmgr' "$STUB_LOG"
}

@test "restore --vars-file without the typed word exits 5 and leaves the file alone" {
    backup_run save "$SNAP" --vars-file "$VARS"
    set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/dmg.fd"
    before=$(sha256sum < "$BATS_TEST_TMPDIR/dmg.fd")
    backup_run restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd"
    [ "$status" -eq 5 ]
    [ "$(sha256sum < "$BATS_TEST_TMPDIR/dmg.fd")" = "$before" ]
}

@test "restore --vars-file takes --yes and --force with stdin closed" {
    backup_run save "$SNAP" --vars-file "$VARS"
    local flag
    for flag in --yes --force; do
        set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/dmg.fd"
        backup_run_closed restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd" "$flag"
        [ "$status" -eq 0 ]
        [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd" | tr -d ' ')" = "0000,0001" ]
    done
}

@test "restore --vars-file --include-entries appends a deleted entry from its loader path" {
    backup_run save "$SNAP" --vars-file "$VARS"
    virt-fw-vars -i "$VARS.1" -o "$BATS_TEST_TMPDIR/one.fd" >/dev/null 2>&1
    set_var "$BATS_TEST_TMPDIR/one.fd" Timeout 0900 "$BATS_TEST_TMPDIR/dmg.fd"
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd" --include-entries
    [ "$status" -eq 0 ]
    [[ "$output" == *"Recreated Boot0001"* ]]
    [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd" | tr -d ' ')" = "0000,0001" ]
    virt-fw-vars -i "$BATS_TEST_TMPDIR/dmg.fd" --print 2>/dev/null | grep -q 'lambootx64.efi'
}

@test "restore --vars-file --include-entries gives a deleted entry back its own number and label (add-boot-entry)" {
    # A store whose second entry is Boot0005: virt-fw-vars would renumber it 0001.
    virt-fw-vars -i "$VARS" --output-json "$BATS_TEST_TMPDIR/j.json" >/dev/null 2>&1
    jq '(.variables[] | select(.name == "Boot0001")).name = "Boot0005"
        | (.variables[] | select(.name == "BootOrder")).data = "00000500"' "$BATS_TEST_TMPDIR/j.json" > "$BATS_TEST_TMPDIR/j2.json"
    virt-fw-vars -i "$OVMF_VARS" --set-json "$BATS_TEST_TMPDIR/j2.json" -o "$BATS_TEST_TMPDIR/gap.fd" >/dev/null 2>&1
    [ "$(order_of "$BATS_TEST_TMPDIR/gap.fd" | tr -d ' ')" = "0000,0005" ]
    backup_run save "$SNAP" --vars-file "$BATS_TEST_TMPDIR/gap.fd"
    virt-fw-vars -i "$BATS_TEST_TMPDIR/gap.fd" --delete Boot0005 -o "$BATS_TEST_TMPDIR/a.fd" >/dev/null 2>&1
    set_var "$BATS_TEST_TMPDIR/a.fd" BootOrder 0000 "$BATS_TEST_TMPDIR/dmg.fd"
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/dmg.fd" --include-entries
    [ "$status" -eq 0 ]
    [ "$(order_of "$BATS_TEST_TMPDIR/dmg.fd" | tr -d ' ')" = "0000,0005" ]
    [[ "$output$stderr" == *"Recreated Boot0005"* ]]
    virt-fw-vars -i "$BATS_TEST_TMPDIR/dmg.fd" --print 2>/dev/null | grep -qi '^Boot0005 .*lambootx64.efi'
    [ "$(virt-fw-vars -i "$BATS_TEST_TMPDIR/dmg.fd" --print 2>/dev/null | grep -ci '^Boot0001')" -eq 0 ]
}

@test "restore --vars-file without --include-entries reports the missing entry and exits 2" {
    backup_run save "$SNAP" --vars-file "$VARS"
    virt-fw-vars -i "$VARS.1" -o "$BATS_TEST_TMPDIR/one.fd" >/dev/null 2>&1
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/one.fd"
    [ "$status" -eq 2 ]
    [[ "$output" == *"Boot0001"* ]]
    [[ "$output" == *"--include-entries"* ]]
}

@test "restore --vars-file on an unwritable file or a symlink is refused" {
    backup_run save "$SNAP" --vars-file "$VARS"
    cp "$VARS" "$BATS_TEST_TMPDIR/ro.fd"; chmod 0400 "$BATS_TEST_TMPDIR/ro.fd"
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/ro.fd"
    [ "$status" -eq 1 ]
    ln -s "$VARS" "$BATS_TEST_TMPDIR/link.fd"
    backup_run_typed restore restore "$SNAP" --vars-file "$BATS_TEST_TMPDIR/link.fd"
    [ "$status" -eq 1 ]
}

@test "restore --vars-file needs no root" {
    backup_run save "$SNAP" --vars-file "$VARS"
    backup_run_user restore "$SNAP" --vars-file "$VARS" --dry-run
    [ "$status" -eq 3 ] || [ "$status" -eq 0 ]
}

@test "show and list refuse --offline with 6 (they have no offline form)" {
    backup_run show "$SNAP" --offline /nonexistent --dry-run
    [ "$status" -eq 6 ]
    backup_run list --offline /nonexistent --dry-run
    [ "$status" -eq 6 ]
}

# ── a zvol: the variable store on a block device ─────────────────────────
# A plain file stands in for the device (BK_FAKE_BLOCK), 1 MiB with the store in
# its first bytes and a tail the restore must leave alone.

make_zvol() {
    export BK_FAKE_BLOCK="$BATS_TEST_TMPDIR/zvol.img"
    cp "$1" "$BK_FAKE_BLOCK"
    truncate -s 1M "$BK_FAKE_BLOCK"
    printf 'TAIL-OF-THE-ZVOL' | dd of="$BK_FAKE_BLOCK" bs=1 seek=900000 conv=notrunc status=none
}

@test "save --vars-file reads a store from a block device" {
    make_zvol "$VARS"
    backup_run_closed save "$SNAP" --vars-file "$BK_FAKE_BLOCK"
    [ "$status" -eq 0 ]
    [ "$(jq -r .nvram.boot_order "$SNAP")" = "0000,0001" ]
    [ "$(jq -r .nvram.timeout_seconds "$SNAP")" = "3" ]
}

@test "restore --vars-file on a block device changes the store in place, keeps its size and tail, and saves the device first" {
    backup_run save "$SNAP" --vars-file "$VARS"
    set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/dmg.fd"
    make_zvol "$BATS_TEST_TMPDIR/dmg.fd"
    local tail_before
    tail_before=$(tail -c +540673 "$BK_FAKE_BLOCK" | sha256sum)
    cp "$BK_FAKE_BLOCK" "$BATS_TEST_TMPDIR/zvol.orig"
    export BK_BACKUP_CALLS="$BATS_TEST_TMPDIR/backup-calls.log"
    backup_run_closed restore "$SNAP" --vars-file "$BK_FAKE_BLOCK" --yes
    [ "$status" -eq 0 ]
    grep -qxF "backup --device $BK_FAKE_BLOCK" "$BK_BACKUP_CALLS"
    [ "$(stat -c %s "$BK_FAKE_BLOCK")" = "1048576" ]
    [ "$(tail -c +540673 "$BK_FAKE_BLOCK" | sha256sum)" = "$tail_before" ]
    head -c 540672 "$BK_FAKE_BLOCK" > "$BATS_TEST_TMPDIR/out.fd"
    [ "$(order_of "$BATS_TEST_TMPDIR/out.fd" | tr -d ' ')" = "0000,0001" ]
    local d
    d=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-* | head -1)
    cmp "$d/files$(realpath "$BK_FAKE_BLOCK")" "$BATS_TEST_TMPDIR/zvol.orig"
    [ -f "$d/SUCCESS.flag" ]
}

@test "restore --vars-file on a block device --dry-run writes nothing" {
    backup_run save "$SNAP" --vars-file "$VARS"
    set_var "$VARS" BootOrder 01000000 "$BATS_TEST_TMPDIR/dmg.fd"
    make_zvol "$BATS_TEST_TMPDIR/dmg.fd"
    cp "$BK_FAKE_BLOCK" "$BATS_TEST_TMPDIR/zvol.orig"
    backup_run_closed restore "$SNAP" --vars-file "$BK_FAKE_BLOCK" --dry-run
    cmp "$BK_FAKE_BLOCK" "$BATS_TEST_TMPDIR/zvol.orig"
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a block device bigger than 64 MiB isn't read as a variable store" {
    make_zvol "$VARS"
    truncate -s 70M "$BK_FAKE_BLOCK"
    backup_run_closed save "$SNAP" --vars-file "$BK_FAKE_BLOCK"
    [ "$status" -ne 0 ]
    [[ "$output$stderr" == *"64 MiB"* ]]
}

# What efibootmgr writes: a partition node before the file path, and options.
# virt-fw-vars prints it as Partition(nr=1)/FilePath(...) optdata=...
os_entry_hex() {
    python3 -c 'import struct, uuid
u = lambda s: s.encode("utf-16-le") + b"\0\0"
dp = struct.pack("<BBHIQQ", 4, 1, 42, 1, 0x800, 0x100000) + uuid.UUID("e62b105b-dbc0-4b33-bac4-d08ba016529b").bytes_le + b"\x02\x02"
dp += struct.pack("<BBH", 4, 4, 4 + len(u("\\EFI\\debian\\shimx64.efi"))) + u("\\EFI\\debian\\shimx64.efi") + b"\x7f\xff\x04\x00"
print((struct.pack("<IH", 1, len(dp)) + u("debian") + dp + b"\x01\x00\xff").hex())'
}

@test "--vars-file saves an entry an OS made and puts it back byte for byte" {
    local hex
    hex=$(os_entry_hex)
    set_var "$VARS" Boot0007 "$hex" "$VARS.os"
    set_var "$VARS.os" BootOrder 070000000100 "$VARS"
    backup_run save "$SNAP" --vars-file "$VARS"
    [ "$(jq -r '.entries[] | select(.bootnum=="0007") | .loader_path' "$SNAP")" = '\EFI\debian\shimx64.efi' ]
    virt-fw-vars -i "$VARS" -d Boot0007 -o "$VARS.lost" >/dev/null 2>&1
    cp "$VARS.lost" "$VARS"
    backup_run restore "$SNAP" --vars-file "$VARS" --include-entries --yes
    [ "$status" -eq 0 ]
    [ "$(order_of "$VARS")" = "0007, 0000, 0001" ]
    virt-fw-vars -i "$VARS" --output-json "$BATS_TEST_TMPDIR/out.json" >/dev/null 2>&1
    [ "$(jq -r '.variables[] | select(.name=="Boot0007") | .data' "$BATS_TEST_TMPDIR/out.json")" = "$hex" ]
}
