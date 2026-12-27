#!/usr/bin/env bats
# The stable identity of a disk (size, serial, WWN, MBR signature bytes 440 to
# 443): recorded when a backup is made, compared before a restore. An element
# that is absent on either side says nothing either way. lsblk is a stub, the
# "disk" is a plain file, nothing is attached.

load support/helpers

setup() {
    lbt_isolate_env
    DISK="$BATS_TEST_TMPDIR/disk.bin"
    head -c 4096 /dev/zero > "$DISK"
    printf '\x78\x56\x34\x12' | dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_SIZE=2147483648 STUB_SERIAL="SN 001/x" STUB_WWN="0x5000c500a1b2c3d4" STUB_PTTYPE=dos
    lbt_stub lsblk 'col=""; while [ $# -gt 0 ]; do [ "$1" = "-o" ] && col="$2"; shift; done
case "$col" in
  SIZE) [ -n "$STUB_SIZE" ] && echo "$STUB_SIZE" ;;
  SERIAL) echo "$STUB_SERIAL" ;;
  WWN) echo "$STUB_WWN" ;;
  PTTYPE) echo "$STUB_PTTYPE" ;;
  *) exit 1 ;;
esac'
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
}

@test "disk_size_bytes prints the size in bytes" {
    [ "$(disk_size_bytes "$DISK")" = "2147483648" ]
}

@test "disk_size_bytes fails when lsblk can't tell, and for a zero size" {
    STUB_SIZE="" run disk_size_bytes "$DISK"
    [ "$status" -eq 1 ]
    STUB_SIZE=0 run disk_size_bytes "$DISK"
    [ "$status" -eq 1 ]
}

@test "disk_lsblk_field keeps only safe characters and an empty value is a valid answer" {
    [ "$(disk_lsblk_field "$DISK" SERIAL)" = "SN001x" ]
    STUB_SERIAL="" run disk_lsblk_field "$DISK" SERIAL
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "disk_mbr_signature reads bytes 440 to 443 as eight hex digits" {
    [ "$(disk_mbr_signature "$DISK")" = "78563412" ]
}

@test "disk_mbr_signature of a short or missing file fails" {
    : > "$BATS_TEST_TMPDIR/short.bin"
    run disk_mbr_signature "$BATS_TEST_TMPDIR/short.bin"
    [ "$status" -eq 1 ]
    run disk_mbr_signature "$BATS_TEST_TMPDIR/none.bin"
    [ "$status" -eq 1 ]
}

@test "disk_identity_json is one valid object with the four elements" {
    lbt_require_jq
    run disk_identity_json "$DISK"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e --arg d "$DISK" '.device == $d and .size_bytes == 2147483648 and .serial == "SN001x" and .wwn == "0x5000c500a1b2c3d4" and .signature == "78563412"' >/dev/null
}

@test "disk_identity_json fails without a size, and says why on stderr" {
    STUB_SIZE="" run --separate-stderr disk_identity_json "$DISK"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == *"size"* ]]
}

@test "disk_identity_write writes the sidecar format the migrate tool reads" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    run cat "$BATS_TEST_TMPDIR/id.txt"
    [ "$output" = "format 1
kind to-uefi
disk $DISK
size_bytes 2147483648
serial SN001x
wwn 0x5000c500a1b2c3d4
signature 78563412" ]
}

@test "disk_identity_compare: the same disk matches" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 0 ]
}

@test "disk_identity_compare: a different size is a mismatch naming both sizes" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    STUB_SIZE=1073741824 run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 1 ]
    [[ "$output" == *"1073741824"* && "$output" == *"2147483648"* ]]
}

@test "disk_identity_compare: a different serial is a mismatch" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    STUB_SERIAL=OTHER run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 1 ]
    [[ "$output" == *"serial"* ]]
}

@test "disk_identity_compare: a different MBR signature is a mismatch" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    printf '\x01\x02\x03\x04' | dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 1 ]
    [[ "$output" == *"signature"* ]]
}

@test "disk_identity_compare: an element absent on the disk is neutral while another matches" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    STUB_SERIAL="" STUB_WWN="" run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 0 ]
}

@test "disk_identity_compare: an element absent from the record is neutral too" {
    STUB_SERIAL="" STUB_WWN="" disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 0 ]
}

@test "disk_identity_compare: when nothing is present on both sides the answer is neutral, exit 3" {
    STUB_SERIAL="" STUB_WWN="" head -c 4096 /dev/zero > "$DISK"
    STUB_SERIAL="" STUB_WWN="" disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    STUB_SERIAL="" STUB_WWN="" run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 3 ]
}

@test "disk_identity_compare: a disk whose size can't be read is undetermined, exit 2" {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    STUB_SIZE="" run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 2 ]
}

@test "disk_identity_compare: a missing or unreadable record is undetermined, exit 2" {
    run disk_identity_compare "$BATS_TEST_TMPDIR/none.txt" "$DISK"
    [ "$status" -eq 2 ]
}

@test "disk_identity_compare: a record without a size is undetermined, exit 2" {
    printf 'format 1\nkind to-uefi\ndisk %s\nserial SN001x\n' "$DISK" > "$BATS_TEST_TMPDIR/id.txt"
    run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 2 ]
}

@test "an all-zero signature is absent: it neither matches nor contradicts" {
    head -c 4096 /dev/zero > "$DISK"
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/id.txt" to-uefi
    printf '\x01\x02\x03\x04' | dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    run disk_identity_compare "$BATS_TEST_TMPDIR/id.txt" "$DISK"
    [ "$status" -eq 0 ]
}

# ── the manifest carries kind and disk ────────────────────────────────────

@test "backup_dir_new with a kind and a disk records both in MANIFEST.json" {
    lbt_require_jq
    d=$(backup_dir_new migrate to-uefi "$DISK")
    jq -e --arg disk "$DISK" '.kind == "to-uefi" and .disk.device == $disk and .disk.size_bytes == 2147483648 and .disk.signature == "78563412"' "$d/MANIFEST.json" >/dev/null
}

@test "backup_dir_new with no extra arguments writes the manifest it always wrote" {
    lbt_require_jq
    d=$(backup_dir_new migrate)
    jq -e 'has("kind") | not' "$d/MANIFEST.json" >/dev/null
    jq -e 'has("disk") | not' "$d/MANIFEST.json" >/dev/null
}

@test "backup_dir_new refuses a disk whose identity can't be read, with no directory left" {
    STUB_SIZE="" run backup_dir_new migrate to-uefi "$DISK"
    [ "$status" -eq 1 ]
    run bash -c 'ls "$1" | wc -l' _ "$LAMBOOT_BACKUP_ROOT"
    [ "$output" = "0" ]
}

@test "backup_dir_new refuses a kind with odd characters" {
    run backup_dir_new migrate 'to uefi' "$DISK"
    [ "$status" -eq 1 ]
}

@test "backup_before_mutation takes --kind and --disk, and a later manifest rewrite keeps them" {
    lbt_require_jq
    f="$BATS_TEST_TMPDIR/payload"; echo data > "$f"
    backup_before_mutation migrate --kind to-uefi --disk "$DISK" "$f" 2>/dev/null
    jq -e '.kind == "to-uefi" and .disk.size_bytes == 2147483648 and (.files | length) == 1' "$LAMBOOT_BACKUP_REF/MANIFEST.json" >/dev/null
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
}

@test "disk_identity_compare reads the disk element from a MANIFEST.json" {
    d=$(backup_dir_new migrate to-uefi "$DISK")
    run disk_identity_compare "$d/MANIFEST.json" "$DISK"
    [ "$status" -eq 0 ]
    STUB_SIZE=4096 run disk_identity_compare "$d/MANIFEST.json" "$DISK"
    [ "$status" -eq 1 ]
}

@test "disk_identity_compare on a manifest with no disk element is undetermined, exit 2" {
    d=$(backup_dir_new migrate)
    run disk_identity_compare "$d/MANIFEST.json" "$DISK"
    [ "$status" -eq 2 ]
}

# ── the GPT identifier of a converted disk ──────────────────────────────────

# A record made before a conversion, then the disk converted: GPT, another MBR
# signature, and post-conversion.txt holding the identifier it has now.
converted() {
    disk_identity_write "$DISK" "$BATS_TEST_TMPDIR/rec.txt" backup
    printf 'format 1\nguid 11111111-2222-3333-4444-555555555555\n' > "$BATS_TEST_TMPDIR/post-conversion.txt"
    printf '\x00\x00\x00\x01' | dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=gpt STUB_GUID="${1:-11111111-2222-3333-4444-555555555555}"
    lbt_stub sgdisk '[ -n "$STUB_GUID" ] || exit 1; echo "Disk identifier (GUID): ${STUB_GUID^^}"'
}

@test "disk_gpt_guid prints the identifier in lower case, and fails when there is none" {
    converted
    [ "$(disk_gpt_guid "$DISK")" = 11111111-2222-3333-4444-555555555555 ]
    STUB_GUID="" run disk_gpt_guid "$DISK"
    [ "$status" -eq 1 ]
}

@test "a matching GPT identifier settles a disk whose MBR signature the conversion changed" {
    converted
    run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK" "$BATS_TEST_TMPDIR/post-conversion.txt"
    [ "$status" -eq 0 ]
    run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK"
    [ "$status" -eq 1 ]
}

@test "another GPT identifier is another disk, and one that can't be read decides nothing" {
    converted 99999999-2222-3333-4444-555555555555
    run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK" "$BATS_TEST_TMPDIR/post-conversion.txt"
    [ "$status" -eq 1 ]
    [[ "$output" == *"GPT identifier"* ]]
    STUB_GUID="" run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK" "$BATS_TEST_TMPDIR/post-conversion.txt"
    [ "$status" -eq 2 ]
}

@test "on a disk that isn't GPT the sidecar is ignored, and a missing sidecar is no sidecar" {
    converted
    printf '\x78\x56\x34\x12' | dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    STUB_PTTYPE=dos run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK" "$BATS_TEST_TMPDIR/post-conversion.txt"
    [ "$status" -eq 0 ]
    run disk_identity_compare "$BATS_TEST_TMPDIR/rec.txt" "$DISK" "$BATS_TEST_TMPDIR/none.txt"
    [ "$status" -eq 0 ]
}
