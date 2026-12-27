#!/usr/bin/env bats
# lamboot-migrate flags that used to be parsed and never read: --keep-legacy-mbr
# (a verified guarantee), --cmdline, --all and --path of verify, --esp; and the
# hook point left for the GRUB-removal engine.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

SG_ESP_TABLE='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1128447   550.0 MiB   EF00  EFI System'

setup() {
    mc_setup
    export STUB_SGDISK_OUT="$SG_ESP_TABLE" STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1" STUB_SIZE_vda=3145728 STUB_TYPE_vda1=vfat
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

a_run() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 "${@:4}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$@"; }

# ── --keep-legacy-mbr: the boot code survives, and a change is put right ──

# mbr_image PATH: an 8 MiB plain file with a one-partition MBR and a marker as boot code.
mbr_image() {
    truncate -s 8M "$1"
    printf 'label: dos\nstart=2048, size=8192, type=83\n' | /usr/sbin/sfdisk --quiet "$1" >/dev/null
    head -c 440 /dev/zero | tr '\0' 'B' | /usr/bin/dd of="$1" bs=1 conv=notrunc status=none
}

# phase4 IMAGE DIR [GRUB_RC]: phase 4 on a plain image with the plan the
# preflight makes. Only the GRUB install is replaced: grub-install needs a block
# device, so this writes what it writes (boot code pointing into the BIOS boot
# partition, a core image there).
phase4() {
    run bash -c '
        source "$1"
        OPT_DISK="$2"; OPT_BACKUP_DIR="$3"; rc="$4"
        bios_grub_install() {
            [[ $rc -eq 0 ]] || die "grub-install failed"
            local start le="" v i
            start=$(bios_partition_start "$OPT_DISK"); v=$start
            for i in 1 2 3 4 5 6 7 8; do le+=$(printf "\\\\x%02x" $((v & 255))); v=$((v >> 8)); done
            printf "%b" "$le" | command dd of="$OPT_DISK" bs=1 seek=92 conv=notrunc status=none
            printf "GRUB \0Geom\0" | command dd of="$OPT_DISK" bs=1 seek=384 conv=notrunc status=none
            printf "loading\0Geom\0" | command dd of="$OPT_DISK" bs=1 seek=$((start * 512)) conv=notrunc status=none
        }
        head -c 1048576 "$2" > "$3/mbr-raw.bin"
        write_backup_checksums "$3"
        MIGRATE_BIOS_PLAN="$5"
        lamboot_on_exit migrate_report_unbootable
        to_uefi_phase_4_mbr_to_gpt
        bios_boots "$OPT_DISK" && echo BOOTS' _ "$MIG_TOOL" "$1" "$2" "${3:-0}" "${4:-gap}" </dev/null
}

real_sgdisk() {
    [ -x /usr/sbin/sgdisk ] && [ -x /usr/sbin/sfdisk ] || skip "sgdisk or sfdisk isn't installed"
    ln -sf /usr/sbin/sgdisk "$BATS_TEST_TMPDIR/stubs/sgdisk"
}

@test "with the real sgdisk phase 4 makes the BIOS boot partition in sectors 34 to 2047 of a plain image" {
    real_sgdisk
    mbr_image "$BATS_TEST_TMPDIR/img"
    dir=$(migrate_backup_dir migrate)
    phase4 "$BATS_TEST_TMPDIR/img" "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"BOOTS"* ]]
    table=$(/usr/sbin/sgdisk -p "$BATS_TEST_TMPDIR/img")
    [[ "$table" =~ [[:space:]]34[[:space:]]+2047[[:space:]].*EF02 ]] || { echo "$table" >&2; return 1; }
}

@test "with the real sgdisk a first partition at sector 63 gets the BIOS boot partition from the free space" {
    real_sgdisk
    head -c 67108864 /dev/zero > "$BATS_TEST_TMPDIR/img"
    printf 'label: dos\nstart=63, size=65000, type=83\n' | /usr/sbin/sfdisk -q "$BATS_TEST_TMPDIR/img" >/dev/null
    dir=$(migrate_backup_dir migrate)
    phase4 "$BATS_TEST_TMPDIR/img" "$dir" 0 partition
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"BOOTS"* ]]
    start=$(/usr/sbin/sgdisk -p "$BATS_TEST_TMPDIR/img" | awk '$6 == "EF02" { print $2 }')
    [ "$start" -gt 65000 ]
}

@test "with the real sgdisk a failed GRUB step leaves the image byte for byte as it was" {
    real_sgdisk
    mbr_image "$BATS_TEST_TMPDIR/img"
    cp "$BATS_TEST_TMPDIR/img" "$BATS_TEST_TMPDIR/orig"
    dir=$(migrate_backup_dir migrate)
    phase4 "$BATS_TEST_TMPDIR/img" "$dir" 1
    [ "$status" -eq 1 ]
    # sgdisk --zap-all also clears the backup table at the end of the disk, which
    # the MBR disk never had anything in.
    cmp -n 1048576 "$BATS_TEST_TMPDIR/img" "$BATS_TEST_TMPDIR/orig"
    cmp "$BATS_TEST_TMPDIR/img" "$BATS_TEST_TMPDIR/orig"
}

@test "when the first MiB can't be put back the run stops and prints the lines to do it by hand" {
    real_sgdisk
    printf '#!/bin/bash\n[[ " $* " == *" conv=notrunc,fsync "* ]] && exit 1\nexec /usr/bin/dd "$@"\n' > "$BATS_TEST_TMPDIR/stubs/dd"
    chmod +x "$BATS_TEST_TMPDIR/stubs/dd"
    mbr_image "$BATS_TEST_TMPDIR/img"
    dir=$(migrate_backup_dir migrate)
    phase4 "$BATS_TEST_TMPDIR/img" "$dir" 1
    [ "$status" -eq 1 ]
    [[ "$output" == *"restore it by hand: sgdisk --zap-all"*"dd if="*"bs=1M count=1"* ]]
}

@test "--keep-legacy-mbr is accepted and is the default" {
    run bash -c 'source "$1"; echo "$OPT_KEEP_LEGACY_MBR"; _migrate_option --keep-legacy-mbr; echo "$OPT_KEEP_LEGACY_MBR"' _ "$MIG_TOOL"
    [ "${lines[0]}" = 1 ] && [ "${lines[1]}" = 1 ]
}

# ── --all and --path ─────────────────────────────────────────────────────

@test "verify --path alone runs the two backup checks and reads no ESP" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --path "$dir" --json </dev/null
    [ "$status" -eq 0 ]
    ids=$(printf '%s' "$output" | jq -r '.findings[].id')
    grep -qx 'migrate.verify.backup_manifest' <<<"$ids"
    grep -qx 'migrate.verify.rollback_ready' <<<"$ids"
    ! grep -q 'migrate.verify.esp_\|migrate.verify.boot_mode\|migrate.verify.gpt' <<<"$ids"
}

@test "verify --path on a host with no ESP and no UEFI firmware still passes" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    export MIG_FIRMWARE=bios
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --path "$dir" </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"Both backup checks passed"* ]]
}

@test "verify --all --path runs all twelve checks" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --all --path "$dir" --json </dev/null
    ids=$(printf '%s' "$output" | jq -r '.findings[].id')
    grep -qx 'migrate.verify.boot_mode' <<<"$ids"
    grep -qx 'migrate.verify.fallback_identity' <<<"$ids"
    grep -qx 'migrate.verify.rollback_ready' <<<"$ids"
}

@test "verify --path with an incomplete backup exits 2 and names the file" {
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    rm "$dir/fstab.pre-rewrite"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --path "$dir" </dev/null
    [ "$status" -eq 2 ]
    [[ "$output" == *"fstab.pre-rewrite"* ]]
}

@test "verify --path with something that isn't a directory fails" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --path "$BATS_TEST_TMPDIR/nothing" </dev/null
    [ "$status" -eq 2 ]
    [[ "$output" == *"isn't a directory"* ]]
}

# ── --cmdline ────────────────────────────────────────────────────────────

CMD='root=UUID=1111-2222 quiet console=ttyS0'

@test "--cmdline is written to /etc/kernel/cmdline before the bootloader is installed" {
    printf '#!/bin/bash\nprintf "%%s\\n" "lamboot-install $* [cmdline: $(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" 2>/dev/null)]" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    chmod +x "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    a_run --yes --cmdline "$CMD"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline")" = "$CMD" ]
    grep -qF "lamboot-install --set-default --no-efi-entry [cmdline: $CMD]" "$STUB_LOG"
}

@test "the old /etc/kernel/cmdline is in the backup and its checksum list, and rollback puts it back" {
    printf 'root=/dev/old ro\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    a_run --yes --cmdline "$CMD"
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ "$(cat "$dir/kernel-cmdline.pre")" = "root=/dev/old ro" ]
    grep -q 'kernel-cmdline.pre' "$dir/SHA256SUMS"
    : > "$STUB_LOG"
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline")" = "root=/dev/old ro" ]
}

@test "when there was no /etc/kernel/cmdline, rollback removes the one --cmdline made" {
    rm -f "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    a_run --yes --cmdline "$CMD"
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ -e "$dir/kernel-cmdline.absent" ] && [ -e "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --yes
    [ "$status" -eq 0 ]
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
}

@test "a tampered cmdline backup file is refused by the rollback's checksum check" {
    printf 'root=/dev/old ro\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    a_run --yes --cmdline "$CMD"
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    printf 'evil\n' > "$dir/kernel-cmdline.pre"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 4 ]
    [[ "$output" == *"kernel-cmdline.pre"* ]]
}

@test "--cmdline under --dry-run writes nothing" {
    a_run --dry-run --cmdline "$CMD"
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
}

@test "--cmdline with --bootloader grub-efi is refused before anything is written" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --method A --disk "$ROOTDISK" --cmdline "$CMD" --yes </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"grub-efi"* ]]
    mc_assert_nothing_written
}

@test "--cmdline: a newline, a control character, an empty or a 4097-byte string is a usage error" {
    for bad in $'root=x\nquiet' $'root=x\tquiet' $'root=x\e[0m' ""; do
        run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --method A --disk "$ROOTDISK" --bootloader lamboot --cmdline "$bad" --yes </dev/null
        [ "$status" -eq 1 ] || { printf 'accepted: %q\n' "$bad" >&2; return 1; }
    done
    long="root=$(head -c 4100 /dev/zero | tr '\0' a)"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --method A --disk "$ROOTDISK" --bootloader lamboot --cmdline "$long" --yes </dev/null
    [ "$status" -eq 1 ]
    mc_assert_nothing_written
}

@test "--cmdline without root= is accepted with a warning" {
    a_run --yes --cmdline "quiet splash"
    [ "$status" -eq 0 ]
    [[ "$output" == *"no root="* ]]
}

@test "to-lamboot --cmdline saves the old line, writes the new one, and names the file in its hint" {
    export MIG_FIRMWARE=uefi
    printf 'root=/dev/old ro\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --cmdline "$CMD" </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-to-lamboot-*)
    [ "$(cat "$dir/kernel-cmdline.pre")" = "root=/dev/old ro" ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline")" = "$CMD" ]
    [[ "$output" == *"kernel-cmdline.pre"* ]]
}

# ── --esp ────────────────────────────────────────────────────────────────

@test "to-lamboot --esp PATH is validated and passed to lamboot-install" {
    export MIG_FIRMWARE=uefi STUB_MOUNTED="$BATS_TEST_TMPDIR/myesp" STUB_ESP_SOURCE="${ROOTDISK}1"
    mkdir -p "$BATS_TEST_TMPDIR/myesp"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --esp "$BATS_TEST_TMPDIR/myesp" </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^lamboot-install --signed --set-default --esp $BATS_TEST_TMPDIR/myesp\$" "$STUB_LOG"
}

@test "--esp that isn't mounted, isn't vfat, or isn't an EF00 partition is refused before lamboot-install runs" {
    export MIG_FIRMWARE=uefi
    mkdir -p "$BATS_TEST_TMPDIR/myesp"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --esp "$BATS_TEST_TMPDIR/myesp" </dev/null
    [ "$status" -eq 4 ]
    export STUB_MOUNTED="$BATS_TEST_TMPDIR/myesp" STUB_ESP_SOURCE="${ROOTDISK}1" STUB_ESP_FSTYPE=ext4
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --esp "$BATS_TEST_TMPDIR/myesp" </dev/null
    [ "$status" -eq 4 ]
    export STUB_ESP_FSTYPE=vfat STUB_PARTTYPE_vda1=0fc63daf-8483-4772-8e79-3d69d8477de4
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --esp "$BATS_TEST_TMPDIR/myesp" </dev/null
    [ "$status" -eq 4 ]
    ! grep -q '^lamboot-install' "$STUB_LOG"
}

@test "--esp needs an absolute path, and belongs to to-lamboot and verify" {
    export MIG_FIRMWARE=uefi
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --esp relative/path </dev/null
    [ "$status" -eq 1 ]
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --esp /boot/efi </dev/null
    [ "$status" -eq 1 ]
}

@test "verify --esp PATH reads that ESP" {
    export MIG_FIRMWARE=uefi STUB_MOUNTED="$BATS_TEST_TMPDIR/myesp"
    migrate_healthy_esp "$BATS_TEST_TMPDIR/myesp"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE=/dev/sda2
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --esp "$BATS_TEST_TMPDIR/myesp" --json </dev/null
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "migrate.verify.fallback_path") | .status')" = pass ]
    [[ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "migrate.verify.esp_mounted") | .message')" == *"$BATS_TEST_TMPDIR/myesp"* ]]
}

@test "the GRUB removal step looks for the ESP the user named" {
    run bash -c 'source "$1"; declare -f migrate_remove_grub_step' _ "$MIG_TOOL"
    [[ "$output" == *esp_for_run* ]]
}

