#!/usr/bin/env bats
# lamboot-migrate to-uefi keeps a converted disk bootable under Legacy firmware
# (LABU-01): the conversion makes a BIOS boot partition and puts GRUB for BIOS
# into it before anything else, and undoes itself when that fails.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() { lg_setup; }
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

sg_first_at() { export STUB_TYPE_vda1=vfat STUB_SGDISK_OUT="Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            $1         1128447   550.0 MiB   EF00  EFI System"; }

line_of() { grep -n -m1 -E "$1" "$STUB_LOG" | cut -d: -f1; }

@test "one sgdisk run converts and makes the BIOS boot partition, then GRUB for BIOS is installed before anything else" {
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -qE "^sgdisk --mbrtogpt .*--new=0:34:2047 .*ef02.* $ROOTDISK\$" "$STUB_LOG"
    grep -q "^grub-install --target=i386-pc $ROOTDISK\$" "$STUB_LOG"
    [ "$(line_of '^sgdisk --mbrtogpt')" -lt "$(line_of '^grub-install --target=i386-pc')" ]
    [ "$(line_of '^grub-install --target=i386-pc')" -lt "$(line_of '^(mkfs|apt-get install -y grub|dnf|pacman|zypper|grub-install --target=x86_64)')" ]
    grep -q '^state done$' "$(lg_backup_dir)/bios-boot.txt"
    [[ "$output" == *"also boots under Legacy"* ]]
    [[ "$output" != *"440 bytes"* ]]
}

@test "preflight says Legacy boot is kept and writes nothing" {
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Legacy BIOS boot is kept"* ]]
    mc_assert_nothing_written
    ! grep -q '^grub-install' "$STUB_LOG"
}

@test "a dry run names both writes and makes neither" {
    lg_keep_disk
    lg_run --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"DRY-RUN: would exec: sgdisk --mbrtogpt"*"ef02"* ]]
    [[ "$output" == *"DRY-RUN: would exec: grub-install --target=i386-pc"* ]]
    lg_disk_is_as_before
    ! grep -q '^grub-install' "$STUB_LOG"
}

@test "the confirmation warns about the two writes and a power loss between them" {
    lg_run_typed yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"a few seconds"* && "$output" == *"power"* ]]
}

@test "when GRUB for BIOS fails to install the disk is put back and nothing else happens" {
    lg_keep_disk
    export STUB_BIOS_GRUB_RC=1
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
    [[ "$output" == *"put back"* ]]
    ! grep -qE '^(mkfs|apt-get|dnf)' "$STUB_LOG"
    grep -q '^state restored$' "$(lg_backup_dir)/bios-boot.txt"
    [ ! -e "$(lg_backup_dir)/phase-4.done" ]
}

@test "when grub-install succeeds and wrote nothing the check fails and the disk is put back" {
    lg_keep_disk
    export STUB_BIOS_GRUB_NOOP=1
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
    [[ "$output" == *"put back"* ]]
}

@test "when sgdisk fails after writing the table the disk is put back" {
    lg_keep_disk
    export STUB_SGDISK_CONVERT_RC=4
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
}

@test "INT while GRUB installs puts the disk back" {
    lg_keep_disk
    export STUB_BIOS_GRUB_SIGNAL=INT
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
}

@test "TERM while GRUB installs puts the disk back" {
    lg_keep_disk
    export STUB_BIOS_GRUB_SIGNAL=TERM
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
}

@test "HUP while GRUB installs puts the disk back" {
    lg_keep_disk
    export STUB_BIOS_GRUB_SIGNAL=HUP
    lg_run --yes
    [ "$status" -ne 0 ]
    lg_disk_is_as_before
}

@test "a BIOS loader that isn't GRUB: --yes converts, warns and records that Legacy boot is lost" {
    lg_bytes "$ROOTDISK" 384 'SYSLINUX\0\0\0'
    run --separate-stderr bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 --yes --json <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [ "$status" -eq 0 ] || { echo "$output $stderr" >&2; return 1; }
    [[ "$stderr" == *"will NOT boot under Legacy"* ]]
    [ "$(echo "$output" | jq -r '[.findings[] | select(.id == "migrate.preflight.legacy_boot_lost")] | length')" -ge 1 ]
    grep -qx "sgdisk --mbrtogpt $ROOTDISK" "$STUB_LOG"
    ! grep -q '^grub-install --target=i386-pc' "$STUB_LOG"
}

@test "a BIOS loader that isn't GRUB: the word yes is not enough" {
    lg_bytes "$ROOTDISK" 384 'SYSLINUX\0\0\0'
    lg_run_typed yes
    [ "$status" -ne 0 ]
    ! grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
}

@test "a BIOS loader that isn't GRUB: the word no-legacy-boot converts" {
    lg_bytes "$ROOTDISK" 384 'SYSLINUX\0\0\0'
    lg_run_typed no-legacy-boot
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
}

@test "a BIOS loader that isn't GRUB: --auto alone does not convert" {
    lg_bytes "$ROOTDISK" 384 'SYSLINUX\0\0\0'
    lg_run --auto
    [ "$status" -ne 0 ]
    ! grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
}

@test "missing i386-pc modules are named before anything is written" {
    rm -r "$LAMBOOT_ETC_ROOT/usr/lib/grub"
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64
    [[ "$output" == *"will NOT boot under Legacy"* && "$output" == *"i386-pc"* ]]
    mc_assert_nothing_written
}

@test "openSUSE's module directory counts" {
    rm -r "$LAMBOOT_ETC_ROOT/usr/lib/grub"
    mkdir -p "$LAMBOOT_ETC_ROOT/usr/share/grub2/i386-pc"
    : > "$LAMBOOT_ETC_ROOT/usr/share/grub2/i386-pc/normal.mod"
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64
    [[ "$output" == *"Legacy BIOS boot is kept"* ]]
}

@test "a first partition at sector 63 gets a 1 MiB BIOS boot partition from the free space" {
    sg_first_at 63
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -qE "^sgdisk --mbrtogpt --new=0:0:\+1M .*ef02.* $ROOTDISK\$" "$STUB_LOG"
    ! grep -q -- '--new=0:34:2047' "$STUB_LOG"
}

@test "a first partition at sector 63 and no room for the partition is announced, not refused" {
    sg_first_at 63
    # 1 MiB is free after the partition: not the 2 the BIOS boot partition needs.
    export STUB_BLOCKDEV_SZ=$((1128447 + 2048))
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"will NOT boot under Legacy"* && "$output" == *"no room"* ]]
}

@test "--stage convert redoes the GRUB step a run did not finish" {
    export STUB_PTTYPE_vda=gpt
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    printf 'format 1\nmethod A\nbootloader lamboot\nesp_size_mb 64\ndisk %s\nroot_disk %s\n' "$ROOTDISK" "$ROOTDISK" > "$dir/run-state.txt"
    printf 'format 1\nplan gap\nstate pending\n' > "$dir/bios-boot.txt"
    printf 'done x\n' > "$dir/phase-3.done"
    printf 'format 1\nguid 5B1C2D3E-1111-2222-3333-444455556666\n' > "$dir/post-conversion.txt"
    (cd "$dir" && sha256sum post-conversion.txt >> SHA256SUMS)
    echo 34 > "$LG_GPT"
    run bash -c 'bash "$1" "$2" to-uefi --stage convert --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^grub-install --target=i386-pc $ROOTDISK\$" "$STUB_LOG"
    ! grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
    grep -q '^state done$' "$dir/bios-boot.txt"
}

@test "a disk that was GPT before the run is left as it is on the BIOS side" {
    export STUB_PTTYPE_vda=gpt
    echo 34 > "$LG_GPT"
    lg_bytes "$ROOTDISK" 92 '\x22\x00\x00\x00\x00\x00\x00\x00'
    lg_bytes "$ROOTDISK" $((34 * 512)) 'loading\0Geom\0'
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -q '^grub-install --target=i386-pc' "$STUB_LOG"
}

@test "Method B installs GRUB for BIOS in the target, with dev, proc and sys bound, before the ESP" {
    export LG_TARGET_TREE="$BATS_TEST_TMPDIR/target"
    mkdir -p "$LG_TARGET_TREE/etc" "$LG_TARGET_TREE/usr/sbin" "$LG_TARGET_TREE/usr/lib/grub/i386-pc"
    printf 'ID=debian\n' > "$LG_TARGET_TREE/etc/os-release"
    mkdir -p "$LG_TARGET_TREE/usr/bin"; : > "$LG_TARGET_TREE/usr/bin/apt-get"; chmod +x "$LG_TARGET_TREE/usr/bin/apt-get"
    printf 'UUID=1111-2222 / ext4 defaults 0 1\n' > "$LG_TARGET_TREE/etc/fstab"
    export STUB_UUID_vdb1=1111-2222
    : > "$LG_TARGET_TREE/usr/lib/grub/i386-pc/normal.mod"
    printf '#!/bin/sh\n' > "$LG_TARGET_TREE/usr/sbin/grub-install"
    chmod +x "$LG_TARGET_TREE/usr/sbin/grub-install"
    export STUB_PARTS="$VDB\n${VDB}1 1" STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    : > "$BATS_TEST_TMPDIR/dev/live"
    : > "$VDB"1
    lg_grub_disk "$VDB"
    export STUB_PARTS="$VDB 0\n${VDB}1 1" STUB_SIZE_vdb=3145728
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --esp-size 64 --skip-verify --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    grep -q "^chroot [^ ]*/mnt/lamboot-target grub-install --target=i386-pc $VDB\$" "$STUB_LOG" || { echo "$output" >&2; return 1; }
    for d in /dev /proc /sys; do [ "$(line_of "^mount --bind $d ")" -lt "$(line_of '^chroot .*--target=i386-pc')" ]; done
    mkfs_line=$(line_of '^mkfs')
    [ -z "$mkfs_line" ] || [ "$(line_of '^chroot .*--target=i386-pc')" -lt "$mkfs_line" ]
}

@test "--keep-legacy-mbr is still accepted and its help says what it does today" {
    lg_run --yes --keep-legacy-mbr
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    run bash "$MIG_TOOL" help to-uefi
    [[ "$output" == *"--keep-legacy-mbr"* && "$output" != *"440 bytes"* ]]
}

# ── verify ───────────────────────────────────────────────────────────────

verify_note() {
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vda=gpt
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --backup-dir "$dir" --json </dev/null
    note=$(echo "$output" | jq -r '[.findings[] | select(.id == "migrate.verify.legacy_mbr")][0] | "\(.status) \(.title) \(.context)"')
}

@test "verify says the disk boots under Legacy only with a BIOS boot partition and a GRUB core in it" {
    echo 34 > "$LG_GPT"
    lg_bytes "$ROOTDISK" 92 '\x22\x00\x00\x00\x00\x00\x00\x00'
    lg_bytes "$ROOTDISK" $((34 * 512)) 'loading\0Geom\0'
    verify_note
    [[ "$note" == "pass "*"boots under Legacy firmware too"* ]] || { echo "$note" >&2; return 1; }
}

@test "verify warns UEFI only and names rollback when there is no BIOS boot partition" {
    verify_note
    [[ "$note" == "fail "*"UEFI only"* ]] || { echo "$note" >&2; return 1; }
    [[ "$output" == *"rollback"* ]]
}

@test "verify warns when the partition is there and holds no GRUB core" {
    echo 34 > "$LG_GPT"
    lg_bytes "$ROOTDISK" 92 '\x22\x00\x00\x00\x00\x00\x00\x00'
    verify_note
    [[ "$note" == "fail "* ]] || { echo "$note" >&2; return 1; }
}

@test "verify after a rollback doesn't say the MBR disk boots under UEFI only" {
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vda=dos
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --backup-dir "$dir" --json </dev/null
    note=$(echo "$output" | jq -r '[.findings[] | select(.id == "migrate.verify.legacy_mbr")][0] | "\(.status) \(.title)"')
    [[ "$note" == "skip The disk has an MBR partition table" ]] || { echo "$note" >&2; return 1; }
    [[ "$output" != *"boots under UEFI only"* ]]
}

# ── rollback ─────────────────────────────────────────────────────────────

@test "rollback after a conversion restores the first MiB and takes the BIOS boot partition with the GPT" {
    lg_keep_disk
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    export STUB_PTTYPE_vda=gpt
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$(lg_backup_dir)"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    lg_disk_is_as_before
    [ ! -e "$LG_GPT" ]
}

# ── GRUB removal ends the Legacy fallback ────────────────────────────────

a_bios_grub() {
    echo 34 > "$LG_GPT"
    lg_bytes "$ROOTDISK" 92 '\x22\x00\x00\x00\x00\x00\x00\x00'
    lg_bytes "$ROOTDISK" $((34 * 512)) 'loading\0Geom\0'
}

@test "the dry run of a GRUB removal says the Legacy fallback ends with it" {
    a_bios_grub
    run bash -c 'source "$1"; THE_DISK="$2"
        detect_target_disk() { printf "%s" "$THE_DISK"; }
        esp_for_run() { printf /nowhere; }
        _lamboot_is_on_esp() { return 1; }
        LAMBOOT_DRY_RUN=1; OPT_REMOVE_GRUB=1
        migrate_remove_grub_step' _ "$MIG_TOOL" "$ROOTDISK"
    [[ "$output" == *"ends the Legacy"* ]] || { echo "$output" >&2; return 1; }
}

@test "verify says the Legacy fallback ended once GRUB was removed" {
    a_bios_grub
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vda=gpt
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run bash -c 'source "$1"; migrate_removal_state() { printf removed; }
        _have_tool() { command -v "$1" >/dev/null; }
        verify_legacy_mbr_note "$2"; print_findings_human' _ "$MIG_TOOL" "$dir"
    [[ "$output" == *"GRUB was removed"* && "$output" != *"boots under Legacy firmware too"* ]] || { echo "$output" >&2; return 1; }
}
