#!/usr/bin/env bats
# A rollback can't change the snapshots made while the system was converted, so
# it names them and says what to do with them.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-harness/initrd

ESP_UUID=43FF-0DAB

setup() {
    migrate_setup
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$DISK" STUB_BACKING_DISKS="$DISK"
    export STUB_PARTS="${DISK}1 1\n${DISK}2 2"
    export DISK ESP_UUID ESP_MOUNTED="$BATS_TEST_TMPDIR/esp.mounted"
    dir=$(migrate_to_uefi_backup "$DISK")
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=gpt
    initrd_standins
    printf 'UUID=0000 / btrfs defaults 0 0\n' > "$dir/fstab.pre-rewrite"
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt fstab.pre-rewrite default-grub disk-identity.txt > SHA256SUMS)
    # The conversion is the backup's time, 2026-12-24 10:00:00 UTC.
    export SNAPSHOTS='0,\n1,2026-12-20 08:00:00\n2,2026-12-24 09:59:59\n3,2026-12-24 10:05:00\n4,2026-12-25 11:00:00'
    cat > "$BATS_TEST_TMPDIR/stubs/snapper" <<'X'
#!/bin/bash
printf '%s\n' "snapper $*" >> "$STUB_LOG"
[[ -z "${STUB_SNAPPER_FAIL:-}" ]] || exit 1
printf 'number,date\n'
printf '%b\n' "$SNAPSHOTS"
X
    chmod +x "$BATS_TEST_TMPDIR/stubs/snapper"
}

opensuse() {
    mkdir -p "$1/etc/grub.d" "$1/usr/bin"
    : > "$1/etc/grub.d/80_suse_btrfs_snapshot"
    cp "$BATS_TEST_TMPDIR/stubs/snapper" "$1/usr/bin/snapper"
    printf 'UUID=0000 / btrfs defaults 0 0\n' > "$1/etc/fstab"
}

rollback_it() { migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" "$@"; }

@test "rollback names the snapshots made since the conversion, and no older one" {
    opensuse "$LAMBOOT_ETC_ROOT"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"may not boot"*"3 (2026-12-24 10:05:00), 4 (2026-12-25 11:00:00)"* ]]
    [[ "$output" != *"2026-12-20"* && "$output" != *"09:59:59"* ]]
    [[ "$output" == *"/.snapshots/"*"sudo snapper -c root delete 3-4"* ]]
    [[ "$output" == *"snapper rollback"*"fstab"* ]]
}

@test "many snapshots are a handful and a count, and one is deleted by its number" {
    opensuse "$LAMBOOT_ETC_ROOT"
    SNAPSHOTS=""
    for n in 3 4 5 6 7 8 9; do SNAPSHOTS+="$n,2026-12-25 11:00:0$n\n"; done
    rollback_it
    [[ "$output" == *"7 (2026-12-25 11:00:07), and 2 more"* ]]
    [[ "$output" != *"11:00:08"* && "$output" == *"delete 3-9"* ]]
}

@test "a single snapshot" {
    opensuse "$LAMBOOT_ETC_ROOT"
    export SNAPSHOTS='3,2026-12-25 11:00:00'
    rollback_it
    [[ "$output" == *"snapper -c root delete 3"* && "$output" != *"delete 3-"* ]]
}

@test "the dry run names them too" {
    opensuse "$LAMBOOT_ETC_ROOT"
    rollback_it --dry-run
    [[ "$output" == *"3 (2026-12-24 10:05:00)"* ]]
}

@test "no snapshot since the conversion: no warning" {
    opensuse "$LAMBOOT_ETC_ROOT"
    export SNAPSHOTS='1,2026-12-20 08:00:00'
    rollback_it
    [ "$status" -eq 0 ]
    [[ "$output" != *"may not boot"* ]] || { echo "$output" >&2; return 1; }
}

@test "no snapper: no text" {
    opensuse "$LAMBOOT_ETC_ROOT"
    rm "$LAMBOOT_ETC_ROOT/usr/bin/snapper" "$BATS_TEST_TMPDIR/stubs/snapper"
    command -v snapper >/dev/null && skip "this machine has snapper"
    rollback_it
    [ "$status" -eq 0 ]
    [[ "$output" != *"may not boot"* ]] || { echo "$output" >&2; return 1; }
}

@test "when snapper can't list them, rollback says since when they may not boot" {
    opensuse "$LAMBOOT_ETC_ROOT"
    export STUB_SNAPPER_FAIL=1
    rollback_it
    [ "$status" -eq 0 ]
    [[ "$output" == *"since 2026-12-24 10:00:00"*"may not boot"* ]]
}

@test "no snapshot menu: no warning" {
    opensuse "$LAMBOOT_ETC_ROOT"
    rm "$LAMBOOT_ETC_ROOT/etc/grub.d/80_suse_btrfs_snapshot"
    rollback_it
    [ "$status" -eq 0 ]
    [[ "$output" != *"may not boot"* ]]
}

@test "from live media the list is read in the converted system" {
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK" STUB_UUID_DEVICE="${DISK}1"
    migrate_converted_disk "$DISK"
    opensuse "$TARGET"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^chroot $TARGET snapper " "$STUB_LOG"
    [[ "$output" == *"3 (2026-12-24 10:05:00)"* ]]
}
