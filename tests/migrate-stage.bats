#!/usr/bin/env bats
# lamboot-migrate to-uefi --stage (M3): each finished phase leaves a marker in
# the backup directory, and --stage resumes from one, after checking the
# markers, the disk's identity and what the disk looks like. --reboot (M2) is
# asked for after a verification that passed, and never otherwise.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

SG_ESP_TABLE='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1128447   550.0 MiB   EF00  EFI System'

setup() {
    mc_setup
    # The disk already has an ESP, so a full Method A run reuses it.
    export STUB_SGDISK_OUT="$SG_ESP_TABLE" STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1"
    export STUB_SIZE_vda=3145728 STUB_TYPE_vda1=vfat
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

a_run() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 "${@:4}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$@"; }

# stage_dir UPTO: the backup directory of a Method A run that finished the
# phases up to and including UPTO (3 4 5 6 7 8 9), laid out as the run leaves it.
stage_dir() {
    local upto="$1" dir n
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    printf 'format 1\nmethod A\nbootloader lamboot\nesp_size_mb 64\ndisk %s\nroot_disk %s\n' "$ROOTDISK" "$ROOTDISK" > "$dir/run-state.txt"
    for n in 3 4 5 6 7 8 9; do
        [[ $n -le $upto ]] && printf 'done x\n' > "$dir/phase-$n.done"
    done
    printf '%s' "$dir"
}

resume() { export STUB_PTTYPE_vda="${STUB_PTTYPE_vda-gpt}"; local dir="$1"; shift; run bash -c 'bash "$1" "$2" to-uefi --stage "$3" --backup-dir "$4" "${@:5}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$@"; }

# ── markers ──────────────────────────────────────────────────────────────

@test "a Method A run writes a marker for each phase and keeps them out of SHA256SUMS" {
    a_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    for n in 3 4 5 6 7 8 9 10; do [ -e "$dir/phase-$n.done" ] || { echo "no marker $n" >&2; return 1; }; done
    ! grep -q 'phase-' "$dir/SHA256SUMS"
    (cd "$dir" && sha256sum -c SHA256SUMS >/dev/null)
}

@test "a dry run writes no marker and no backup directory" {
    a_run --dry-run
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "--skip-verify leaves no marker for the verify phase" {
    a_run --yes --skip-verify
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ -e "$dir/phase-9.done" ]
    [ ! -e "$dir/phase-10.done" ]
}

@test "a Method C run marks the shrink and convert phases as skipped" {
    run bash -c 'bash "$1" "$2" to-uefi --method C --bootloader lamboot --esp-size 64 --esp-disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ -e "$dir/phase-3b.skipped" ] && [ -e "$dir/phase-4.skipped" ] && [ -e "$dir/phase-5.done" ]
}

# ── resume ───────────────────────────────────────────────────────────────

@test "resuming at nvram runs only phases 9 and 10: no conversion, no format, no installer" {
    dir=$(stage_dir 8)
    sha_before=$(sha256sum "$dir/mbr-raw.bin" "$dir/SHA256SUMS")
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Phase 9"* && "$output" == *"Phase 10"* ]]
    [[ "$output" != *"Phase 8"* && "$output" != *"Phase 4"* && "$output" != *"Phase 3"* ]]
    ! grep -qE '^(sgdisk (--mbrtogpt|--new|--zap)|mkfs|lamboot-install|apt-get|grub-install)' "$STUB_LOG"
    [ -e "$dir/phase-9.done" ] && [ -e "$dir/phase-10.done" ]
    [ "$sha_before" = "$(sha256sum "$dir/mbr-raw.bin" "$dir/SHA256SUMS")" ]
}

@test "resuming mounts the ESP the earlier run made, from the kernel's name for it" {
    dir=$(stage_dir 8)
    resume "$dir" nvram "$dir" --yes
    grep -q "^mount ${ROOTDISK}1 " "$STUB_LOG"
}

@test "resuming at bootloader runs phase 8 onward" {
    dir=$(stage_dir 7)
    resume "$dir" bootloader "$dir" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Phase 8"* ]]
    grep -q '^lamboot-install ' "$STUB_LOG"
    [ -e "$dir/phase-8.done" ]
}

@test "resuming the verify stage asks nothing and writes nothing but its marker" {
    dir=$(stage_dir 9)
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT/BOOTX64.EFI" lamboot
    resume "$dir" verify "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    mc_assert_nothing_written
}

@test "the resume prompt is the typed word, --yes answers it, --auto and --force don't" {
    dir=$(stage_dir 8)
    export STUB_PTTYPE_vda=gpt
    run bash -c 'bash "$1" "$2" to-uefi --stage nvram --backup-dir "$3" --auto --force </dev/null' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 5 ] || { echo "$status $output" >&2; return 1; }
    [ ! -e "$dir/phase-9.done" ]
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT/BOOTX64.EFI" lamboot
    run bash -c 'printf "resume\n" | bash "$1" "$2" to-uefi --stage nvram --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ]
    [ -e "$dir/phase-9.done" ]
}

# ── refusals, each with no write ─────────────────────────────────────────

@test "stages before the point of no return are refused once phase 4 is done" {
    dir=$(stage_dir 8)
    for st in convert shrink; do
        resume "$dir" "$st" "$dir" --yes
        [ "$status" -eq 4 ] || { echo "$st: $status" >&2; return 1; }
    done
    mc_assert_nothing_written
}

@test "the backup stage is never repeated: the saved disk image is never replaced" {
    dir=$(stage_dir 8)
    resume "$dir" backup "$dir" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a stage whose earlier marker is missing is refused and names the phase" {
    dir=$(stage_dir 8)
    rm "$dir/phase-6.done"
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"phase 6"* ]]
    mc_assert_nothing_written
}

@test "a stage after the conversion needs phase 4 marked" {
    dir=$(stage_dir 3)
    resume "$dir" esp "$dir" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a stage that needs a GPT disk is refused when the disk is still MBR" {
    dir=$(stage_dir 8)
    export STUB_PTTYPE_vda=dos
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"GPT"* ]]
    mc_assert_nothing_written
}

@test "a stage that needs an ESP is refused when the disk has none" {
    dir=$(stage_dir 8)
    export STUB_SGDISK_OUT='Number  Start (sector)    End (sector)  Size       Code  Name\n   1  2048  100000  x  8300  Linux'
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"no ESP"* ]]
    mc_assert_nothing_written
}

@test "the disk must be the one the backup was made from" {
    dir=$(stage_dir 8)
    printf 'x' | /usr/bin/dd of="$ROOTDISK" bs=1 seek=441 conv=notrunc status=none
    /usr/bin/dd if=/dev/zero of="$ROOTDISK" bs=1 seek=440 count=4 conv=notrunc status=none
    printf '\xde\xad\xbe\xef' | /usr/bin/dd of="$ROOTDISK" bs=1 seek=440 conv=notrunc status=none
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"isn't the disk"* ]]
    mc_assert_nothing_written
}

@test "--stage needs --backup-dir, a known name, and an agreeing --method and --bootloader" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --stage nvram </dev/null
    [ "$status" -eq 1 ]
    dir=$(stage_dir 8)
    resume "$dir" frobnicate "$dir" --yes
    [ "$status" -eq 1 ]
    resume "$dir" nvram "$dir" --yes --method B
    [ "$status" -eq 1 ]
    resume "$dir" nvram "$dir" --yes --bootloader systemd-boot
    [ "$status" -eq 1 ]
    mc_assert_nothing_written
}

@test "a backup directory that isn't a complete to-uefi backup is refused" {
    dir=$(stage_dir 8)
    rm "$dir/disk-identity.txt"
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"disk-identity.txt"* ]]
    mc_assert_nothing_written
}

@test "a backup directory without run-state.txt is refused, not guessed" {
    dir=$(stage_dir 8)
    rm "$dir/run-state.txt"
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "Method C: the carrier's ESP is never created twice, and resuming at nvram works" {
    run bash -c 'bash "$1" "$2" to-uefi --method C --bootloader lamboot --esp-size 64 --esp-disk "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    : > "$STUB_LOG"
    export STUB_PTTYPE_vdb=gpt STUB_SGDISK_OUT="$SG_ESP_TABLE" STUB_PARTS="$VDB\n${VDB}1 1"
    resume "$dir" esp "$dir" --yes
    [ "$status" -eq 4 ]
    rm "$dir/phase-9.done" "$dir/phase-10.done"
    resume "$dir" nvram "$dir" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    mc_assert_root_never_written
    ! grep -q '^sgdisk --new' "$STUB_LOG"
}

# ── --target-disk ────────────────────────────────────────────────────────

@test "--target-disk is --disk" {
    run bash -c 'source "$1"; _migrate_option --target-disk /dev/vdz /dev/vdz; echo "$OPT_DISK"; _migrate_option --target-disk=/dev/vdy; echo "$OPT_DISK"' _ "$MIG_TOOL"
    [ "${lines[0]}" = /dev/vdz ]
    [ "${lines[1]}" = /dev/vdy ]
}

@test "--target-disk names the disk of a real run" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --target-disk "$3" --bootloader lamboot --esp-size 64 --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^sgdisk --mbrtogpt $ROOTDISK\$" "$STUB_LOG"
}

@test "--target-disk as the last word is a usage error" {
    run timeout 5 bash "$MIG_TOOL" status --target-disk </dev/null
    [ "$status" -eq 1 ]
}

# ── --reboot ─────────────────────────────────────────────────────────────

@test "--reboot with --skip-verify is refused before anything is written" {
    a_run --yes --reboot --skip-verify
    [ "$status" -eq 4 ]
    ! grep -q '^systemctl' "$STUB_LOG"
    mc_assert_nothing_written
}

@test "--reboot after a passing verification and --yes restarts through systemctl" {
    a_run --yes --reboot
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^systemctl reboot$' "$STUB_LOG"
}

@test "--reboot asks for the word REBOOT, and the word answers it" {
    run bash -c 'printf "no-legacy-boot\nREBOOT\n" | bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 --reboot' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^systemctl reboot$' "$STUB_LOG"
}

@test "--reboot with --auto alone doesn't restart" {
    run bash -c 'printf "yes\n" | bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 --reboot --auto' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    ! grep -q '^systemctl' "$STUB_LOG"
}

@test "--reboot under --dry-run doesn't restart" {
    a_run --dry-run --reboot
    ! grep -q '^systemctl' "$STUB_LOG"
}

@test "--reboot with no kernel for the new loader exits 1, says it does not boot and doesn't call systemctl" {
    rm "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    a_run --yes --reboot
    [ "$status" -eq 1 ]
    [[ "$output" == *"does NOT boot"* ]]
    ! grep -q '^systemctl' "$STUB_LOG"
}

@test "to-lamboot --reboot restarts after LamBoot is installed" {
    export MIG_FIRMWARE=uefi
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --reboot --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^systemctl reboot$' "$STUB_LOG"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --reboot </dev/null
    [ "$status" -eq 1 ]
}

# ── PARTUUID names ───────────────────────────────────────────────────────

@test "resuming at fstab rewrites the PARTUUID names the stopped run had not reached" {
    dir=$(stage_dir 5)
    printf '2048 a1b2c3d4-01 fs-root\n' > "$dir/partuuid-before.txt"
    printf '#!/bin/bash\necho "2048 11111111-2222-3333-4444-555555555555 1"\n' > "$BATS_TEST_TMPDIR/stubs/partx"
    chmod +x "$BATS_TEST_TMPDIR/stubs/partx"
    printf 'PARTUUID=a1b2c3d4-01 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    resume "$dir" fstab "$dir" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^UUID=fs-root / ext4' "$LAMBOOT_ETC_ROOT/etc/fstab"
    grep -q 'a1b2c3d4-01 11111111-2222' "$dir/partuuid-map.txt"
}
