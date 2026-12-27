#!/usr/bin/env bats
# A backup made before 0.10.0 has no disk-identity.txt and no SHA256SUMS, so this
# version can't tie it to a disk or check its files. verify still exits 2 for it
# (the exit code is deliberate), but the finding has to say why: the backup was
# made by an earlier version, what still can be checked, and how to get a
# verified one.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE=/dev/sda2
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P"
    export MIG_NO_TOOLS="sgdisk"
}

# older_backup: what 0.9.2 left behind: the manifest its library wrote (tool
# version 0.7.6), the disk's first MiB, the partition table, fstab, default-grub,
# the NVRAM listing and the success flag. No disk-identity.txt, no SHA256SUMS.
older_backup() {
    local dir
    dir=$(migrate_backup_dir migrate)
    head -c 1048576 /dev/zero > "$dir/mbr-raw.bin"
    printf 'GPT-BACKUP-STUB\n' > "$dir/partition-table.gpt"
    printf 'UUID=0000 / ext4 defaults 0 1\n' > "$dir/fstab.pre-rewrite"
    printf 'GRUB_TIMEOUT=5\n' > "$dir/default-grub"
    printf 'BootOrder: 0001\n' > "$dir/efi-vars.txt"
    : > "$dir/SUCCESS.flag"
    printf '%s' "$dir"
}

finding() { printf '%s' "$output" | jq -r --arg id "$1" --arg f "$2" '[.findings[] | select(.id == $id)][0] | '"$2"; }

@test "verify exits 2 for a backup made before 0.10.0, as it did" {
    older_backup >/dev/null
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 2 ]
    [ "$(finding migrate.verify.rollback_ready .status)" = fail ]
}

@test "the finding's title says the backup was made by an earlier version and can't be verified to the 0.10.0 standard" {
    older_backup >/dev/null
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    title=$(finding migrate.verify.rollback_ready .title)
    [[ "$title" == *"made by an earlier version"* ]]
    [[ "$title" == *"0.10.0"* ]]
}

@test "the message names the version that made it, what is missing and what is there" {
    dir=$(older_backup)
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    msg=$(finding migrate.verify.rollback_ready .message)
    [[ "$msg" == *"lamboot-migrate 0.7.6"* ]]
    [[ "$msg" == *"disk-identity.txt"* ]]
    [[ "$msg" == *"SHA256SUMS"* ]]
    [[ "$msg" == *"mbr-raw.bin"* ]]
    [[ "$msg" == *"no rollback"* || "$msg" == *"refuses it"* ]]
    [ "$(finding migrate.verify.rollback_ready .context.backup_dir)" = "$dir" ]
    [ "$(finding migrate.verify.rollback_ready '.context.missing | join(",")')" = "disk-identity.txt,SHA256SUMS" ]
}

@test "the remediation says how to get a verified backup and what to do with this one" {
    older_backup >/dev/null
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    rem=$(finding migrate.verify.rollback_ready '.remediation.summary // .remediation.text // (.remediation | tostring)')
    [[ "$rem" == *"to-uefi"* ]]
    [[ "$rem" == *"verified backup"* ]]
    [[ "$rem" == *"by hand"* ]]
}

@test "the other checks still run and pass beside it" {
    older_backup >/dev/null
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding migrate.verify.backup_manifest .status)" = pass ]
    [ "$(finding migrate.verify.esp_partition .status)" = pass ]
}

@test "rollback of it is refused with exit 4, says why, and writes nothing" {
    dir=$(older_backup)
    disk=$(migrate_fake_disk vdb)
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --disk "$disk" --yes </dev/null
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"made by lamboot-migrate 0.7.6, before 0.10.0"* ]]
    assert_no_destructive_call
}

@test "a 0.10.0 backup that lost only its checksums is not called an older one" {
    dir=$(migrate_to_uefi_backup "$(migrate_fake_disk vdb)")
    rm "$dir/SHA256SUMS"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 2 ]
    [[ "$(finding migrate.verify.rollback_ready .title)" != *"earlier version"* ]]
    [[ "$(finding migrate.verify.rollback_ready .message)" == *"SHA256SUMS is missing"* ]]
}

@test "a complete backup still passes check 11" {
    migrate_to_uefi_backup "$(migrate_fake_disk vdb)" >/dev/null
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding migrate.verify.rollback_ready .status)" = pass ]
}
