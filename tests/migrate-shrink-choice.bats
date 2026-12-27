#!/usr/bin/env bats
# What gets shrunk for the ESP: the root without asking, anything else only when
# --shrink-partition names it, and nothing that changed since the plan.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers
load fixtures/small/migrate-roots/helpers

setup() {
    rt_setup
    export STUB_BLOCKDEV_SZ=2099200
    export STUB_SGDISK_OUT='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1050623   512.0 MiB   8300  Linux\n   2         1050624         2099166   512.0 MiB   8300  Linux'
    printf '#!/bin/bash\nprintf "Block size:               4096\\nBlock count:              131072\\nFree blocks:              120000\\n"\n' > "$BATS_TEST_TMPDIR/stubs/dumpe2fs"
    cat > "$BATS_TEST_TMPDIR/stubs/sfdisk" <<'SFDISK'
#!/bin/bash
printf '%s\n' "sfdisk $*" >> "$STUB_LOG"
# The real one reads its script to the end; a stand-in that exits before that
# breaks the tool's pipe, now and then.
[[ " $*" != *" -N"* ]] || cat > /dev/null
if [[ "$1" == -d ]]; then
    printf '%s1 : start=        2048, size=     1048576, type=83\n' "$2"
    printf '%s2 : start=     %s, size=     1048543, type=83\n' "$2" "${RT_SFDISK_START:-1050624}"
fi
exit 0
SFDISK
    chmod +x "$BATS_TEST_TMPDIR"/stubs/{dumpe2fs,sfdisk}
    command -v _lamboot_is_block >/dev/null || true
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

convert() { migrate_run to-uefi --method B --disk "$VDB" --esp-size 64 --yes "$@"; }
no_shrink() { ! grep -qE '^(resize2fs|e2fsck|sfdisk -N)' "$STUB_LOG"; }

@test "a last partition that is data is not shrunk without being named" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    convert
    [ "$status" -eq 4 ]
    rt_says "--shrink-partition ${VDB}2"
    mc_assert_nothing_written
}

@test "preflight says the same as the conversion would" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "--shrink-partition ${VDB}2"
}

@test "a data partition that is named is planned, with its size and role shown" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    rt_preflight --shrink-partition "${VDB}2"
    rt_says "will shrink ${VDB}2 (ext4, label none, 511 MB, not the root filesystem"
}

@test "a root on the last partition is shrunk without being named" {
    rt_data 1; rt_system 2 UUID=BBBB-2222
    rt_preflight
    rt_says "will shrink ${VDB}2"
    rt_says "the root filesystem of the system being converted"
}

@test "only the last partition can be named" {
    rt_system 1 UUID=AAAA-1111; rt_data 2
    rt_preflight --shrink-partition "${VDB}1"
    [ "$status" -eq 4 ]
    rt_says "only the last partition"
}

@test "a partition table that changed since the plan stops before the shrink" {
    rt_data 1; rt_system 2 UUID=BBBB-2222
    export RT_SFDISK_START=999999
    convert
    [ "$status" -ne 0 ]
    rt_says "not shrinking"
    no_shrink
}

@test "preflight refuses a mounted partition it would have to shrink" {
    rt_data 1; rt_system 2 UUID=BBBB-2222
    export STUB_FINDMNT_OUT=/mnt/x
    rt_preflight
    [ "$status" -eq 4 ]
    rt_says "Cannot shrink mounted filesystem ${VDB}2"
}
