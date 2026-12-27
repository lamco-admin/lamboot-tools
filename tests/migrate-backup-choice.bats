#!/usr/bin/env bats
# Which backup rollback and verify use when more than one disk was converted,
# and which disk is the target when the root spans several.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ONE=$(migrate_fake_disk vdb a1b2c3d4)
    TWO=$(migrate_fake_disk vdc 0badf00d)
    export STUB_ROOT_SOURCE="$ONE" STUB_BACKING_DISKS="$ONE"
}

@test "rollback without --backup-dir refuses with a list when two disks have backups" {
    a=$(migrate_to_uefi_backup "$ONE")
    b=$(migrate_to_uefi_backup "$TWO")
    migrate_run rollback
    [ "$status" -eq 4 ]
    [[ "$output" == *"$a"* && "$output" == *"$b"* ]]
    assert_no_destructive_call
}

@test "rollback --disk takes that disk's backup even when another is newer" {
    a=$(migrate_to_uefi_backup "$ONE")
    b=$(migrate_to_uefi_backup "$TWO")
    migrate_run rollback --disk "$ONE" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"$a"* && "$output" != *"$b"* ]]
}

@test "status says why no disk is chosen when the root spans several" {
    export STUB_BACKING_DISKS="$ONE $TWO"
    migrate_run status
    [ "$status" -eq 0 ]
    [[ "$output" == *"spans several disks"* ]]
}
