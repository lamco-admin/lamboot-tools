#!/usr/bin/env bats
# lamboot-migrate used to carry copies of functions the shared library now has
# (each marked as a library request). The copies are gone and the tool calls the
# library's, so a fix to one reaches every tool.

load fixtures/small/migrate-harness/helpers

setup() { migrate_setup; }

defined_in() {
    bash -c 'shopt -s extdebug; source "$1"; declare -F "$2"' _ "$MIG_TOOL" "$1" | awk '{ print $3 }'
}

@test "the PE check, the disk helpers and the atomic replace come from the library, not from the tool" {
    for f in is_pe32plus disk_size_bytes disk_lsblk_field disk_mbr_signature replace_file_atomically; do
        [ "$(defined_in "$f")" = "$MIG_REPO/lib/lamboot-toolkit-lib.sh" ] || { echo "$f is defined in $(defined_in "$f")" >&2; return 1; }
        ! grep -q "^$f()" "$MIG_TOOL"
    done
}

@test "the confirmation helpers come from the library and the tool keeps no fallback copy" {
    [ "$(defined_in confirm_explicit)" = "$MIG_REPO/lib/lamboot-toolkit-lib.sh" ]
    run bash -c 'source "$1"; declare -f migrate_confirm_explicit' _ "$MIG_TOOL"
    [[ "$output" == *"confirm_explicit"* ]]
    [[ "$output" != *"--yes given: answering"* ]]
}

@test "the disk identity record is written by the library in the format rollback reads" {
    run bash -c 'source "$1"; declare -f write_disk_identity' _ "$MIG_TOOL"
    [[ "$output" == *"disk_identity_write"* ]]
    disk=$(migrate_fake_disk vdb a1b2c3d4)
    run bash -c 'source "$1"; write_disk_identity "$2" "$3"; cat "$3"' _ "$MIG_TOOL" "$disk" "$BATS_TEST_TMPDIR/id.txt"
    [ "$status" -eq 0 ]
    [[ "$output" == *"format 1"* ]]
    [[ "$output" == *"kind to-uefi"* ]]
    [[ "$output" == *"disk $disk"* ]]
    [[ "$output" == *"size_bytes 3145728"* ]]
    [[ "$output" == *"signature a1b2c3d4"* ]]
}

@test "write_disk_identity still refuses with exit 4 when the disk's size can't be read" {
    export STUB_LSBLK_FAIL=1
    disk=$(migrate_fake_disk vdb)
    run bash -c 'source "$1"; write_disk_identity "$2" "$3"' _ "$MIG_TOOL" "$disk" "$BATS_TEST_TMPDIR/id.txt"
    [ "$status" -eq 4 ]
    [ ! -s "$BATS_TEST_TMPDIR/id.txt" ]
}

@test "write_disk_identity still warns when nothing can tie the backup to the disk" {
    disk=$(migrate_fake_disk vdb 00000000)
    run bash -c 'source "$1"; write_disk_identity "$2" "$3"' _ "$MIG_TOOL" "$disk" "$BATS_TEST_TMPDIR/id.txt"
    [ "$status" -eq 0 ]
    [[ "$output" == *"can't be matched to the disk later"* ]]
}

@test "target_path takes the test redirect from the library and only for a non-root run" {
    run bash -c 'source "$1"; declare -f target_path' _ "$MIG_TOOL"
    [[ "$output" == *"lamboot_etc_path"* ]]
    run bash -c 'source "$1"; target_path /etc/fstab' _ "$MIG_TOOL"
    [ "$output" = "$LAMBOOT_ETC_ROOT/etc/fstab" ]
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT=/mnt/t; target_path /etc/fstab' _ "$MIG_TOOL"
    [ "$output" = "/mnt/t/etc/fstab" ]
    run env -u LAMBOOT_ETC_ROOT bash -c 'source "$1"; target_path /etc/fstab' _ "$MIG_TOOL"
    [ "$output" = "/etc/fstab" ]
}

@test "the to-lamboot run and the GRUB removal share one backup directory the library adopted" {
    run bash -c 'source "$1"; declare -f do_to_lamboot' _ "$MIG_TOOL"
    [[ "$output" == *"backup_dir_new to-lamboot to-lamboot"* ]]
    [[ "$output" == *"backup_adopt"* ]]
}

@test "the tool marks no function as a request the library has already answered" {
    ! grep -n 'LIBRARY REQUEST: \(is_pe32plus\|disk_size_bytes\|replace_file_atomically\|confirm_explicit\)' "$MIG_TOOL"
}
