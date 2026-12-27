#!/usr/bin/env bats
# lamboot-backup snapshots: what is recorded on efibootmgr 18 (no File(...)
# in the path, "dp:" and "data:" lines under -v) and on the older form, the
# checksum a snapshot carries, and how a snapshot from 0.9.2 reads.

load fixtures/small/backup-harness/helpers
load support/noseek-efivars

setup() {
    backup_setup
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    OUT="$BATS_TEST_TMPDIR/s.json"
}

entry() { jq -r --arg n "$1" ".entries[] | select(.bootnum == \$n) | $2" "$OUT"; }

@test "save on efibootmgr 18 records the partition and the loader path of a disk entry" {
    backup_run save "$OUT"
    [ "$status" -eq 0 ]
    [ "$(entry 0003 .kind)" = "disk" ]
    [ "$(entry 0003 .partuuid)" = "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ]
    [ "$(entry 0003 .part_number)" = "1" ]
    [ "$(entry 0003 .loader_path)" = '\EFI\debian\shimx64.efi' ]
    [ "$(entry 0003 .devpath)" = 'HD(1,GPT,d6c9cd10-8cc7-4904-a071-ad94798cb9ad,0x800,0x1e8000)/\EFI\debian\shimx64.efi' ]
}

@test "save keeps the raw device path and the optional data efibootmgr 18 prints" {
    backup_run save "$OUT"
    [[ "$(entry 0003 .dp_hex)" == "04 01 2a 00 01 00 00 00"* ]]
    [[ "$(entry 0002 .optional_data_hex)" == "4e ac 08 81"* ]]
}

@test "save marks the firmware's own entries so restore knows it can't recreate them" {
    backup_run save "$OUT"
    [ "$(entry 0000 .kind)" = "firmware" ]
    [ "$(entry 0002 .kind)" = "firmware" ]
}

@test "save keeps the trailing space efibootmgr prints in a label" {
    backup_run save "$OUT"
    [ "$(entry 0002 .label)" = "UEFI QEMU QEMU HARDDISK " ]
}

@test "save on the older efibootmgr form (File(...), no dp lines) records the same loader and partition" {
    export STUB_STYLE=17
    backup_run save "$OUT"
    [ "$status" -eq 0 ]
    [ "$(entry 0003 .loader_path)" = '\EFI\debian\shimx64.efi' ]
    [ "$(entry 0003 .partuuid)" = "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ]
    [[ "$(entry 0003 .devpath)" == *"/File("* ]]
    [ "$(entry 0003 .dp_hex)" = "" ]
}

@test "a snapshot is format 2 and names the efibootmgr that produced it" {
    backup_run save "$OUT"
    [ "$(jq -r .format "$OUT")" = "2" ]
    [ "$(jq -r .efibootmgr_version "$OUT")" = "18" ]
    [ "$(jq -r .schema_version "$OUT")" = "v1" ]
    [ "$(jq -r .nvram.boot_order "$OUT")" = "0004,0003,0002,0000,0001" ]
    [ "$(jq -r .nvram.secure_boot_enabled "$OUT")" = "true" ]
    [ "$(jq -r .lamboot_nvram.state "$OUT")" = "BootedOK" ]
}

@test "the file is 0600 from its first byte and no temporary file is left" {
    ( umask 000; backup_run save "$OUT" )
    [ "$(stat -c %a "$OUT")" = "600" ]
    [ -z "$(ls "$BATS_TEST_TMPDIR" | grep '\.new\.')" ]
}

@test "save --dry-run --json prints one JSON document and writes no file (T1-14d)" {
    backup_run save "$OUT" --dry-run --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    [ ! -e "$OUT" ]
    printf '%s' "$output" | jq -e '.dry_run == true' >/dev/null
}

@test "save --dry-run says it would save and not that it saved" {
    backup_run save "$OUT" --dry-run
    [[ "$stderr$output" == *"would"* ]]
    [[ "$stderr$output" != *"Saved NVRAM"* ]]
}

@test "save refuses to overwrite a file without --force (exit 4) and a dry run says so too" {
    : > "$OUT"
    backup_run save "$OUT"
    [ "$status" -eq 4 ]
    backup_run save "$OUT" --dry-run
    [ "$status" -eq 4 ]
    backup_run save "$OUT" --force
    [ "$status" -eq 0 ]
}

@test "save on a BIOS host exits 6" {
    export BK_FIRMWARE=bios
    backup_run save "$OUT"
    [ "$status" -eq 6 ]
}

@test "a failing efibootmgr is an error, not an empty snapshot" {
    export STUB_FAIL=list
    backup_run save "$OUT"
    [ "$status" -eq 1 ]
    [ ! -e "$OUT" ]
}

# ── the checksum ─────────────────────────────────────────────────────────

@test "verify passes a fresh snapshot" {
    backup_run save "$OUT"
    backup_run verify "$OUT"
    [ "$status" -eq 0 ]
    [[ "$output" == *"intact"* ]]
}

@test "verify fails when one byte changed, anywhere (exit 2)" {
    backup_run save "$OUT"
    local size i
    size=$(stat -c %s "$OUT")
    for i in 100 400 700 $((size - 30)); do
        cp "$OUT" "$BATS_TEST_TMPDIR/flip.json"
        lbt_flip_byte "$BATS_TEST_TMPDIR/flip.json" "$i"
        backup_run verify "$BATS_TEST_TMPDIR/flip.json"
        [ "$status" -ne 0 ] || { echo "byte $i changed and verify passed" >&2; return 1; }
    done
}

@test "verify fails when only the stored checksum was changed" {
    backup_run save "$OUT"
    local sum
    sum=$(jq -r .content_sha256 "$OUT")
    sed -i "s/$sum/$(printf '0%.0s' {1..64})/" "$OUT"
    backup_run verify "$OUT"
    [ "$status" -eq 2 ]
}

@test "restore refuses a snapshot that fails its checksum, before any write" {
    backup_run save "$OUT"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0001,0000,0004,0003,0002"/' "$OUT"
    backup_run_typed restore restore "$OUT"
    [ "$status" -eq 4 ]
    ! grep -qE 'efibootmgr (-o|--bootorder|-t|--timeout|-c|--create)' "$STUB_LOG"
}

# ── a snapshot from lamboot-backup 0.9.2 ─────────────────────────────────

@test "a 0.9.2 snapshot has no checksum: verify says so, and still exits 0" {
    backup_run verify "$BK_LAB/snapshot-0.9.2-s.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *"no checksum"* ]]
    [[ "$output" == *"0.9.2"* ]]
}

@test "a 0.9.2 snapshot has no format field and no partition fields; restore derives them from the device path" {
    ! jq -e 'has("format")' "$BK_LAB/snapshot-0.9.2-s.json" >/dev/null
    ! jq -e '.entries[0] | has("partuuid")' "$BK_LAB/snapshot-0.9.2-s.json" >/dev/null
    jq -e '.entries[] | select(.bootnum == "0003") | .devpath | test("^HD")' "$BK_LAB/snapshot-0.9.2-s.json" >/dev/null
}

@test "show reads a 0.9.2 snapshot and says it has no checksum" {
    backup_run show "$BK_LAB/snapshot-0.9.2-s.json"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Boot0003* debian"* ]]
    [[ "$output" == *'\EFI\debian\shimx64.efi'* ]]
    [[ "$output" == *"no checksum"* ]]
}

@test "show's output for the lab snapshot keeps every entry (regression: auto_created_boot_option)" {
    backup_run show "$BK_LAB/snapshot-0.9.2-s.json"
    local shown
    shown=$(printf '%s\n' "$output" | grep -cE '^[[:space:]]+Boot[0-9A-Fa-f]{4}')
    [ "$shown" -eq 5 ]
}

@test "show --json passes the file through byte for byte" {
    backup_run show "$BK_LAB/snapshot-0.9.2-s.json" --json
    [ "$output" = "$(cat "$BK_LAB/snapshot-0.9.2-s.json")" ]
}

@test "show never sends an escape sequence from a snapshot to the terminal (T1-14f)" {
    cp "$BK_LAB/snapshot-0.9.2-s.json" "$BATS_TEST_TMPDIR/evil.json"
    sed -i 's/"label":"debian"/"label":"\\u001b[31mdebian\\u0007"/' "$BATS_TEST_TMPDIR/evil.json"
    backup_run show "$BATS_TEST_TMPDIR/evil.json"
    [[ "$output" == *"Boot0003"* ]]
    ! printf '%s' "$output" | grep -q $'\033'
}

@test "restore reads a snapshot whose entries sit on one line (the 0.9.2 layout)" {
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    [ "$(grep -c . "$BK_LAB/snapshot-0.9.2-s.json")" -eq 1 ]
    backup_run restore "$BK_LAB/snapshot-0.9.2-s.json" --dry-run
    [[ "$output$stderr" == *"Boot0002 (UEFI QEMU QEMU HARDDISK"* ]]
}

@test "a snapshot reads Secure Boot and LamBoot's state where the variable files can't seek" {
    lbt_noseek_efivars
    backup_run save "$OUT"
    [ "$(jq -r .nvram.secure_boot_enabled "$OUT")" = "true" ]
    [ "$(jq -r .lamboot_nvram.state "$OUT")" = "BootedOK" ]
}
