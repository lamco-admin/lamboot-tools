#!/usr/bin/env bats
# Every confirmation lamboot-migrate asks, as a table of what answers it. The
# release notes carry the table; this file keeps it complete. A new prompt
# without a row fails the inventory, and each unattended form is pinned with
# standard input closed inside the quoted command.
#
#   to-uefi conversion (every method)      --yes, or the word yes
#   Method C new ESP                       --yes, or the word yes
#   Method C erase of a carrier with data  the word erase-NAME; no flag
#   --stage resume                         --yes, or the word resume
#   --reboot                               --yes, or the word REBOOT
#   rollback of a disk the system isn't on --yes, or the word rollback
#   rollback onto the running disk         the word restore-running-disk; no flag
#   rollback of a to-uki run               --yes, or the word rollback
#   to-lamboot --remove-grub               no prompt: it arms, and removes nothing
#   to-lamboot --remove-grub=now           the word remove-grub (or remove-grub-without-boot-test); no flag
#   remove-grub rollback                   --yes, or the word restore-grub
# --auto alone and --force alone answer none of them (0.9.2 let them answer the
# conversion and the rollback).
# The GRUB rows are pinned in tests/migrate-remove-grub-wiring.bats.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    OTHER=$(migrate_fake_disk vdb a1b2c3d4)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
}

@test "inventory: the tool asks exactly the confirmations the table lists" {
    run grep -oE '(migrate_confirm_explicit|confirm_destructive|confirm_routine|confirm) "[A-Z][A-Za-z ]+' "$MIG_TOOL"
    # the function definitions themselves aren't call sites
    sites=$(printf '%s\n' "$output" | sed -E 's/^[a-z_]+ "//' | sort | tr '\n' '|')
    [ "$sites" = "CONVERT |CONVERT |CREATE A NEW ESP ON |ERASE |REBOOT NOW|RESUME the conversion of |ROLLBACK|ROLLBACK|ROLLBACK|ROLLBACK|" ] || { echo "$sites" >&2; return 1; }
    [ "$(grep -cE '^\s*(confirm_routine|confirm) ' "$MIG_TOOL")" -eq 0 ]
}

@test "inventory: the GRUB removal asks through the engine only, and no flag of this tool answers its words" {
    ! grep -nE 'confirm_[a-z]+ .*(remove-grub|restore-grub)' "$MIG_TOOL"
    grep -q 'confirm_destructive' "$MIG_REPO/lib/lamboot-grub-removal.sh"
}

@test "a rollback of another disk: --auto alone and --force alone ask, and with stdin closed that is a no" {
    migrate_converted_disk "$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    for f in --auto --force; do
        run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" "$4" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir" "$f"
        [ "$status" -eq 5 ] || { echo "$f exited $status" >&2; return 1; }
    done
    [ -z "$(stub_calls_of dd)" ]
}

@test "a rollback of another disk: --yes answers with stdin closed" {
    migrate_converted_disk "$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    [[ "$output" == *"confirmation given by --yes"* ]]
}

@test "a rollback of another disk: the word is rollback, and the yes a 0.9.2 script piped doesn't answer it" {
    migrate_converted_disk "$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    migrate_run_stdin yes rollback --backup-dir "$dir"
    [ "$status" -eq 5 ]
    [ -z "$(stub_calls_of dd)" ]
    migrate_run_stdin rollback rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
}

@test "a rollback onto the running disk: no flag answers, with stdin closed that is a no, and the word does" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    for f in "--yes" "--auto" "--force" "--yes --auto --force"; do
        # shellcheck disable=SC2086  # the flags are words
        run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" $4 <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir" "$f"
        [ "$status" -eq 5 ] || { echo "$f exited $status" >&2; return 1; }
    done
    [ -z "$(stub_calls_of dd)" ]
    migrate_run_stdin restore-running-disk rollback --backup-dir "$dir"
    [ "$status" -eq 0 ]
}

@test "the conversion: --auto alone and --force alone are a no with stdin closed, --yes answers" {
    export STUB_SGDISK_OUT='Number  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1000000   488.2 MiB   8300  Linux' STUB_PTTYPE=dos
    export STUB_MBR_OUT='Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83' STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1"
    for f in --auto --force; do
        run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" "$4" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$f"
        [ "$status" -eq 5 ] || { echo "$f exited $status" >&2; return 1; }
    done
    ! grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
}
