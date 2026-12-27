#!/usr/bin/env bats
# lamboot-backup: an entry is its partition, loader path and options. Its number
# isn't, and efibootmgr's printed form of the options changes with the version.

load fixtures/small/backup-harness/helpers

UUID=d6c9cd10-8cc7-4904-a071-ad94798cb9ad
STUB_HD="HD(1,GPT,$UUID,0x800,0x1e8000)"

setup() {
    backup_setup
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    SNAP="$BATS_TEST_TMPDIR/s.json"
}

# The options as efibootmgr 18 prints them: binary, with NUL and 0xff bytes.
OPTS='57 49 4e 44 4f 57 53 00 01 00 ff fe 0a 00'

stub_entry() {
    printf 'Boot%s* %s\t%s/\\EFI\\stub\\vmlinuz.efi\n      dp: 04 01 2a 00 (stub)\n    data: %s\n' \
        "$1" "$2" "$STUB_HD" "$3" > "$STUB_NVRAM/entries/$1"
}
options_of() { awk '/data:/ { sub(/^ *data: */, ""); print }' "$STUB_NVRAM/entries/$1"; }

@test "an entry comes back with its options byte for byte" {
    stub_entry 0005 'stub kernel' "$OPTS"
    printf '0005,0004,0003\n' > "$STUB_NVRAM/order"
    backup_run save "$SNAP"
    rm "$STUB_NVRAM/entries/0005"; printf '0004,0003\n' > "$STUB_NVRAM/order"
    backup_run restore "$SNAP" --include-entries --yes
    [ "$status" -eq 0 ]
    [ "$(options_of 0005)" = "$OPTS" ]
    [ "$(backup_nvram_order)" = "0005,0004,0003" ]
}

@test "a number another entry has taken is not the saved entry: it comes back under a free one" {
    stub_entry 0005 'stub kernel' "$OPTS"
    printf '0005,0003\n' > "$STUB_NVRAM/order"
    backup_run save "$SNAP"
    printf 'Boot0005* Other\t%s/\\EFI\\other\\x.efi\n      dp: 04 01 2a 00 (stub)\n' "$STUB_HD" > "$STUB_NVRAM/entries/0005"
    printf '0005,0003\n' > "$STUB_NVRAM/order"
    backup_run restore "$SNAP" --include-entries --yes
    [ "$status" -eq 0 ]
    num=$(grep -l 'stub kernel' "$STUB_NVRAM"/entries/* | head -n 1); num="${num##*/}"
    [ "$num" != 0005 ]
    [ "$(backup_nvram_order)" = "$num,0003,0005" ]
}

@test "without --include-entries the saved order follows the entries to their new numbers" {
    backup_run save "$SNAP"
    mv "$STUB_NVRAM/entries/0003" "$STUB_NVRAM/entries/0009"
    sed -i 's/^Boot0003/Boot0009/' "$STUB_NVRAM/entries/0009"
    printf '0000,0009,0004\n' > "$STUB_NVRAM/order"
    backup_run restore "$SNAP" --yes
    [ "$(backup_nvram_order)" = "0004,0009,0000,0002,0001" ] || [ "$(backup_nvram_order)" = "0004,0009,0002,0000,0001" ]
}

# efivar NUM LABEL LOADER OPTIONS-HEX: the Boot#### variable as efivarfs holds it.
efivar() {
    python3 - "$LAMBOOT_EFIVARS_DIR/Boot$1-8be4df61-93ca-11d2-aa0d-00e098032b8c" "$2" "$3" "$4" "$UUID" <<'PY'
import struct, sys, uuid
path, label, loader, opts, disk = sys.argv[1:]
u = lambda s: s.encode("utf-16-le") + b"\0\0"
dp = struct.pack("<BBHIQQ", 4, 1, 42, 1, 0x800, 0x1e8000) + uuid.UUID(disk).bytes_le + b"\x02\x02"
dp += struct.pack("<BBH", 4, 4, 4 + len(u(loader))) + u(loader) + b"\x7f\xff\x04\x00"
open(path, "wb").write(struct.pack("<II H", 7, 1, len(dp)).replace(b" ", b"") + u(label) + dp + bytes.fromhex(opts))
PY
}

@test "efibootmgr 17 glues the options to the path: they're read from the variable" {
    local opts=72006f006f0074003d0058002000
    printf 'Boot0005* stub kernel\t%s/File(\\EFI\\stub\\vmlinuz.efi)r.o.o.t.=.X. .\n' "$STUB_HD" > "$STUB_NVRAM/entries/0005"
    efivar 0005 'stub kernel' '\EFI\stub\vmlinuz.efi' "$opts"
    printf '0005,0003\n' > "$STUB_NVRAM/order"
    backup_run save "$SNAP"
    [ "$(jq -r '.entries[] | select(.bootnum=="0005") | .loader_path' "$SNAP")" = '\EFI\stub\vmlinuz.efi' ]
    [ "$(jq -r '.entries[] | select(.bootnum=="0005") | .optional_data_hex' "$SNAP")" = "$opts" ]
    rm "$STUB_NVRAM/entries/0005" "$LAMBOOT_EFIVARS_DIR"/Boot0005-*; printf '0003\n' > "$STUB_NVRAM/order"
    backup_run restore "$SNAP" --include-entries --yes
    [ "$status" -eq 0 ]
    [ "$(options_of 0005 | tr -d ' ')" = "$opts" ]
}

# A 0.9.2 snapshot records no options.
old_snapshot_without() {
    sed "s/shimx64\\.efi/$1/g" "$BK_LAB/snapshot-0.9.2-s.json" > "$SNAP"
    rm "$STUB_NVRAM/entries/0003"; printf '0004,0000,0001\n' > "$STUB_NVRAM/order"
}

@test "a 0.9.2 snapshot: a boot loader is created with exit 0 and the advice about options" {
    old_snapshot_without shimx64.efi
    backup_run restore "$SNAP" --include-entries --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"Created Boot0003"* && "$output" == *"records no options"* ]]
}

@test "a 0.9.2 snapshot: a kernel started directly comes back incomplete, exit 2" {
    old_snapshot_without vmlinuz.efi
    backup_run restore "$SNAP" --include-entries --yes
    [ "$status" -eq 2 ]
    [[ "$output" == *"Boot0003"*"without options"* ]]
}
