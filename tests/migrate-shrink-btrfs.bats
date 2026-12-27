#!/usr/bin/env bats
# A default Fedora disk under BIOS: ext4 /boot, then btrfs to the last sector.
# Room for the ESP and for GPT's backup table comes from shrinking btrfs from
# live media. btrfs is a stand-in here (mounting one needs root); what is real
# is the order of the commands and what stops them.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers
load fixtures/small/migrate-roots/helpers

FIRST_BYTES=$((18425 * 1048576))

setup() {
    rt_setup
    export STUB_BLOCKDEV_SZ=41943040 STUB_SIZE_vdb=41943040 STUB_TYPE_vdb1=ext4 STUB_TYPE_vdb2=btrfs
    export STUB_SGDISK_OUT='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         4196351   2.0 GiB    8300  Linux\n   2         4196352         41943039   18.0 GiB   8300  Linux'
    export BT_SIZE="$BATS_TEST_TMPDIR/btrfs-size" BT_CHECKS="$BATS_TEST_TMPDIR/btrfs-checks"
    echo $((37746688 * 512)) > "$BT_SIZE"
    rt_data 1
    rt_system 2 UUID=BBBB-2222
    cat > "$BATS_TEST_TMPDIR/stubs/btrfs" <<'BTRFS'
#!/bin/bash
printf '%s\n' "btrfs $*" >> "$STUB_LOG"
case "$1 $2" in
    "inspect-internal dump-super")
        printf 'total_bytes\t\t%s\nnum_devices\t\t%s\ndev_item.devid\t\t1\n' "$(cat "$BT_SIZE")" "${BT_DEVICES:-1}" ;;
    "inspect-internal min-dev-size") printf '%s bytes (4.25GiB)\n' "${BT_MIN:-4563402752}" ;;
    "filesystem resize") [[ -n "${BT_RESIZE_NOOP:-}" ]] || printf '%s' "${3#*:}" > "$BT_SIZE"; exit "${BT_RESIZE_RC:-0}" ;;
    "check --readonly")
        echo x >> "$BT_CHECKS"
        [[ "$(wc -l < "$BT_CHECKS")" -ne "${BT_CHECK_FAILS_AT:-0}" ]] || exit 1 ;;
esac
exit 0
BTRFS
    cat > "$BATS_TEST_TMPDIR/stubs/sfdisk" <<'SFDISK'
#!/bin/bash
printf '%s\n' "sfdisk $*" >> "$STUB_LOG"
# The real one reads its script to the end; a stand-in that exits before that
# breaks the tool's pipe, now and then.
[[ " $*" != *" -N"* ]] || cat > /dev/null
if [[ "$1" == -d ]]; then
    printf '%s1 : start=        2048, size=     4194304, type=83\n' "$2"
    printf '%s2 : start=     4196352, size=    37746688, type=83\n' "$2"
fi
exit 0
SFDISK
    chmod +x "$BATS_TEST_TMPDIR"/stubs/{btrfs,sfdisk}
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

convert() { migrate_run to-uefi --method B --disk "$VDB" --esp-size 600 --yes "$@"; }
line_of() { grep -n -m1 -E "$1" "$STUB_LOG" | cut -d: -f1; }
says() { [[ "$output" == *"$1"* ]] || { echo "$output" >&2; cat "$STUB_LOG" >&2; return 1; }; }
partition_kept() { ! grep -qE '^sfdisk -N' "$STUB_LOG"; }

@test "preflight plans the btrfs shrink and writes nothing" {
    rt_preflight
    says "will shrink ${VDB}2"
    says "(btrfs, label"
    ! grep -qE '^(btrfs filesystem resize|btrfs check|sfdisk -N)' "$STUB_LOG"
    grep -q '^mount -t btrfs -o ro,rescue=nologreplay ' "$STUB_LOG"
}

@test "the filesystem is checked, shrunk mounted, read back and checked before the partition is" {
    convert
    says "Partition and filesystem shrunk"
    first=$(line_of '^btrfs check --readonly')
    mounted=$(line_of '^mount -t btrfs -o skip_balance ')
    resize=$(line_of '^btrfs filesystem resize 1:[0-9]+ ')
    second=$(grep -n '^btrfs check --readonly' "$STUB_LOG" | tail -1 | cut -d: -f1)
    part=$(line_of '^sfdisk -N2 ')
    [ "$first" -lt "$mounted" ] && [ "$mounted" -lt "$resize" ] && [ "$resize" -lt "$second" ] && [ "$second" -lt "$part" ] \
        || { cat "$STUB_LOG" >&2; return 1; }
    [ "$part" -lt "$(line_of '^sgdisk --mbrtogpt')" ]
    # The filesystem is as large as its new partition, not larger.
    sectors=$(( $(cat "$BT_SIZE") / 512 ))
    [ "$sectors" -lt 37746688 ]
}

@test "a filesystem that reads back larger than its new partition keeps the partition" {
    export BT_RESIZE_NOOP=1
    convert
    [ "$status" -ne 0 ]
    says "the partition is not shrunk"
    partition_kept
}

@test "a check that fails before the shrink changes nothing" {
    export BT_CHECK_FAILS_AT=1
    convert
    [ "$status" -eq 4 ]
    says "isn't shrunk"
    ! grep -q '^btrfs filesystem resize' "$STUB_LOG"
    partition_kept
}

@test "a check that fails after the shrink keeps the partition" {
    export BT_CHECK_FAILS_AT=2
    convert
    [ "$status" -ne 0 ]
    says "the partition is not shrunk"
    partition_kept
}

@test "a btrfs filesystem on two devices is refused at preflight" {
    export BT_DEVICES=2
    rt_preflight
    [ "$status" -eq 4 ]
    says "only a single-device btrfs is shrunk"
}

@test "a btrfs filesystem with no room to give is refused with its smallest size" {
    export BT_MIN=$((17900 * 1048576))
    rt_preflight
    [ "$status" -eq 4 ]
    says "can't be made smaller than"
}

@test "without btrfs-progs the refusal says so and exits 7" {
    export MIG_NO_TOOLS=btrfs
    convert
    [ "$status" -eq 7 ]
    says "Install btrfs-progs"
}

@test "from the running system the refusal names the reason and both ways out" {
    export STUB_FINDMNT_OUT=/ STUB_ROOT_SOURCE="${VDB}2"
    export LG_TARGET_TREE="$RT_FS/vdb2"
    migrate_run preflight --method A --disk "$VDB" --esp-size 600
    [ "$status" -eq 4 ]
    says "Cannot shrink mounted filesystem ${VDB}2"
    says "none at the end of the disk for the backup table"
    says "sudo lamboot-migrate preflight --method B --disk ${VDB}"
    says "sudo lamboot-migrate to-uefi --method C --esp-disk DEVICE"
    ! grep -qE '^(btrfs filesystem resize|sfdisk -N|sgdisk --mbrtogpt)' "$STUB_LOG"
}

# Real btrfs-progs on a real image: the superblock fields the shrink reads.
@test "the superblock fields are read from a real btrfs image" {
    mk=$(PATH="$PATH:/usr/sbin:/sbin" command -v mkfs.btrfs) || skip "no mkfs.btrfs on this machine"
    real=$(PATH=/usr/bin:/bin:/usr/sbin:/sbin command -v btrfs) || skip "no btrfs on this machine"
    truncate -s 300M "$BATS_TEST_TMPDIR/fs.img"
    "$mk" -q "$BATS_TEST_TMPDIR/fs.img"
    ln -sf "$real" "$BATS_TEST_TMPDIR/stubs/btrfs"
    run bash -c 'source "$1"; printf "%s %s %s\n" "$(btrfs_super "$2" num_devices)" "$(btrfs_super "$2" dev_item.devid)" "$(btrfs_super "$2" total_bytes)"' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/fs.img"
    [ "$output" = "1 1 $((300 * 1048576))" ] || { echo "$output" >&2; return 1; }
}
