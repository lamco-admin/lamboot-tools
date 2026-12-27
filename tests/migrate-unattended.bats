#!/usr/bin/env bats
# The documented unattended forms of lamboot-migrate keep working: --yes answers
# the confirmation of the operation named on the command line (the conversion,
# the rollback of a disk the system isn't running from), never a safety check,
# never the extra word for the disk under /, never the immediate GRUB removal.
# 0.9.2 answered with --auto and --force too; those alone don't any more.

load fixtures/small/migrate-harness/helpers

SG_HEADER='Number  Start (sector)    End (sector)  Size       Code  Name'
SG_P1='   1            2048         1000000   488.2 MiB   8300  Linux'

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    OTHER=$(migrate_fake_disk vdb a1b2c3d4)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
    export STUB_SGDISK_OUT="$SG_HEADER\n$SG_P1" STUB_PTTYPE=dos
    export STUB_MBR_OUT="Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83"
    export STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1"
    }

# Like assert_nothing_written, but the guards read the partition types with
# sfdisk -d, which writes nothing.
assert_nothing_written() {
    local bad
    bad=$(grep -E '^(dd|wipefs|mkfs|sfdisk (-N|--)|sgdisk (--mbrtogpt|--new|--zap|--delete|--clear))' "$STUB_LOG" || true)
    [[ -z "$bad" ]] || { echo "a writing command was called:" >&2; echo "$bad" >&2; return 1; }
}

@test "to-uefi --yes answers the conversion prompt with stdin closed" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [[ "$output" == *"confirmed: CONVERT $ROOTDISK TO UEFI/GPT"*"(confirmation given by --yes)"* ]]
    grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
}

@test "to-uefi --yes answers it with stdin at end of file too" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [[ "$output" == *"given by --yes"* ]]
    grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
}

@test "-y is --yes" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" -y </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
}

@test "--auto alone and --force alone don't answer the conversion prompt" {
    for f in --auto --force; do
        : > "$STUB_LOG"
        run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" "$4" </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$f"
        [ "$status" -eq 5 ] || { echo "$f exited $status" >&2; return 1; }
        ! grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
    done
}

@test "without --yes the typed word still answers" {
    # The fixture disk has no GRUB boot code, so the word is the one that accepts losing Legacy boot.
    migrate_run_stdin "no-legacy-boot" to-uefi --method A --disk "$ROOTDISK"
    grep -q '^sgdisk --mbrtogpt ' "$STUB_LOG"
}

@test "--yes never skips a guard: a --disk that contradicts the method is refused first" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$OTHER"
    [ "$status" -eq 4 ]
    [[ "$output" != *"given by --yes"* ]]
    assert_nothing_written
}

@test "--yes never skips a guard: when the mount state can't be read the run refuses" {
    export STUB_FINDMNT_FAIL=1
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [ "$status" -eq 4 ]
    assert_nothing_written
}

@test "--yes never skips a guard: when lsblk fails the disk can't be identified and the run refuses" {
    export STUB_LSBLK_FAIL=1
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [ "$status" -ne 0 ]
    assert_nothing_written
}

@test "--yes under --dry-run asks nothing and runs nothing" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --yes --dry-run <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [[ "$output" != *"given by --yes"* ]]
    assert_nothing_written
}

@test "the phase 2 prompt is answered by --yes for every method" {
    for m in A B C; do
        run bash -c '
            source "$1"
            MIGRATE_YES_GIVEN=1; OPT_METHOD="$3"; OPT_DISK="$2"; OPT_BOOTLOADER=grub-efi
            to_uefi_phase_2_confirm' _ "$MIG_TOOL" "$OTHER" "$m" < /dev/null
        [ "$status" -eq 0 ] || { echo "method $m exited $status" >&2; return 1; }
    done
}

@test "migrate_confirm_explicit calls the library's confirm_explicit when it exists" {
    run bash -c '
        source "$1"
        confirm_explicit() { echo "library answered: $1 $2"; return 0; }
        migrate_confirm_explicit "Q" "word"' _ "$MIG_TOOL" < /dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"library answered: Q word"* ]]
}

@test "migrate_confirm_explicit: --yes answers, dry run returns 2, no flag reads the typed word" {
    run bash -c 'source "$1"; MIGRATE_YES_GIVEN=1; migrate_confirm_explicit Q word' _ "$MIG_TOOL" < /dev/null
    [ "$status" -eq 0 ]
    run bash -c 'source "$1"; MIGRATE_YES_GIVEN=1; LAMBOOT_DRY_RUN=1; migrate_confirm_explicit Q word' _ "$MIG_TOOL" < /dev/null
    [ "$status" -eq 2 ]
    run bash -c 'source "$1"; migrate_confirm_explicit Q word' _ "$MIG_TOOL" <<<"word"
    [ "$status" -eq 0 ]
    run bash -c 'source "$1"; LAMBOOT_YES=1; LAMBOOT_AUTO=1; LAMBOOT_FORCE=1; migrate_confirm_explicit Q word' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 1 ]
}

@test "rollback --yes answers for a disk the system isn't running from, stdin closed" {
    migrate_converted_disk "$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    [ -n "$(stub_calls_of dd)" ]
}

@test "rollback --auto alone and --force alone don't answer" {
    migrate_converted_disk "$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    for f in --auto --force; do
        run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" "$4" </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir" "$f"
        [ "$status" -eq 5 ]
    done
    assert_nothing_written
}

@test "rollback --yes does not answer the extra word for the disk under /" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run bash -c 'bash "$1" "$2" rollback --backup-dir "$3" --yes </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 5 ]
    assert_nothing_written
}

@test "--yes does not answer the immediate GRUB removal, and arming asks nothing" {
    grep -q 'confirm_destructive' "$MIG_REPO/lib/lamboot-grub-removal.sh"
    run bash -c 'source "$1"; declare -f migrate_remove_grub_step | grep -c "confirm"' _ "$MIG_TOOL"
    [ "$output" = "0" ]
}

@test "the help says --yes is the unattended form and doesn't tell anyone to pipe a word" {
    run bash "$MIG_TOOL" help to-uefi </dev/null
    [[ "$output" == *"--yes"* ]]
    [[ "$output" != *"pipe the word"* ]]
    [[ "$output" != *"don't answer it (pipe"* ]]
    run bash "$MIG_TOOL" help rollback </dev/null
    # The help wraps its notes, wherever the words happen to fall.
    [[ "$(tr -s '[:space:]' ' ' <<<"$output")" == *"--yes answers the rollback prompt"* ]]
}

@test "the tool's own text never says to pipe a word for an unattended run" {
    ! grep -nE 'pipe (the|a) word|echo yes \|' "$MIG_TOOL"
}

@test "Method B: --yes answers the conversion prompt of another disk with stdin closed" {
    export STUB_PARTS="$OTHER 0\n${OTHER}1 1"
    : > "${OTHER}1"
    printf '#!/bin/bash\nd="${*: -1}"; [[ -d "$d" ]] && mkdir -p "$d/etc" "$d/usr/bin" && : > "$d/usr/bin/apt-get" && chmod +x "$d/usr/bin/apt-get" && echo ID=debian > "$d/etc/os-release" && echo "UUID=1111-2222 / ext4 defaults 0 1" > "$d/etc/fstab"\nexit 0\n' > "$BATS_TEST_TMPDIR/stubs/mount"
    # The packages are fetched inside the target before the first write.
    printf '#!/bin/bash\nprintf "%%s\\n" "chroot $*" >> "$STUB_LOG"\nexit 0\n' > "$BATS_TEST_TMPDIR/stubs/chroot"
    chmod +x "$BATS_TEST_TMPDIR/stubs/mount" "$BATS_TEST_TMPDIR/stubs/chroot"
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$OTHER"
    [[ "$output" == *"given by --yes"* ]]
    grep -q "^sgdisk --mbrtogpt $OTHER\$" "$STUB_LOG"
    ! grep -q "^sgdisk --mbrtogpt $ROOTDISK" "$STUB_LOG"
}
