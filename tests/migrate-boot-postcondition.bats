#!/usr/bin/env bats
# lamboot-migrate to-uefi never converts a disk it can't finish with a loader the
# firmware will find (LABU-04): a freshly switched firmware has no boot entry and
# starts only \EFI\BOOT\BOOTX64.EFI.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    DIST="$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64.efi"
    migrate_fake_pe "$DIST" dist
    FALLBACK="$LAMBOOT_ETC_ROOT/boot/efi/EFI/BOOT/BOOTX64.EFI"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

no_lamboot_install() { export MIG_NO_TOOLS="lamboot-install"; }

disk_sum() { sha256sum < "$ROOTDISK"; }

@test "preflight refuses --bootloader lamboot when lamboot-install is missing and names how to get it" {
    no_lamboot_install
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64 --bootloader lamboot
    [ "$status" -ne 0 ]
    [[ "$output" == *"lamboot-install"* && "$output" == *"github.com/lamco-admin/lamboot"* ]]
    mc_assert_nothing_written
}

@test "preflight refuses --bootloader lamboot when the LamBoot binary it would install is missing" {
    rm "$DIST"
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64 --bootloader lamboot
    [ "$status" -ne 0 ]
    [[ "$output" == *"lambootx64.efi"* ]]
}

@test "the conversion without lamboot-install is refused with the disk byte for byte as it was" {
    no_lamboot_install
    before=$(disk_sum)
    lg_run --yes
    [ "$status" -ne 0 ]
    [ "$before" = "$(disk_sum)" ]
    mc_assert_nothing_written
}

@test "the dry run refuses it too" {
    no_lamboot_install
    lg_run --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"lamboot-install"* ]]
}

@test "a resumed run is refused before it writes when lamboot-install has gone" {
    export STUB_PTTYPE_vda=gpt
    dir=$(migrate_to_uefi_backup "$ROOTDISK")
    printf 'format 1\nmethod A\nbootloader lamboot\nesp_size_mb 64\ndisk %s\nroot_disk %s\n' "$ROOTDISK" "$ROOTDISK" > "$dir/run-state.txt"
    for n in 3 4 5 6 7; do printf 'done x\n' > "$dir/phase-$n.done"; done
    printf 'format 1\nguid 5B1C2D3E-1111-2222-3333-444455556666\n' > "$dir/post-conversion.txt"
    (cd "$dir" && sha256sum post-conversion.txt >> SHA256SUMS)
    no_lamboot_install
    run bash -c 'bash "$1" "$2" to-uefi --stage bootloader --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -ne 0 ]
    [[ "$output" == *"lamboot-install"* ]]
    ! grep -qE '^(apt-get|grub-install|lamboot-install)' "$STUB_LOG"
}

@test "with lamboot-install present the conversion ends with LamBoot at the fallback path" {
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp "$FALLBACK" "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot/lambootx64.efi"
}

@test "when nothing reaches the fallback path the run fails and says the disk does not boot" {
    rm "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot/lambootx64.efi"
    lg_run --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"does NOT boot under UEFI"* ]]
    [[ "$output" == *"boots under Legacy"* ]]
    [[ "$output" != *"Migration complete"* ]]
    dir=$(lg_backup_dir)
    [ ! -e "$dir/phase-9.done" ]
}

@test "a failing lamboot-install ends in exit 1 and says the disk does not boot, not exit 2" {
    export STUB_RC_lamboot_install=2
    lg_run --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"does NOT boot under UEFI"* ]]
}

@test "without Legacy boot the message says it boots under neither and gives rollback" {
    lg_bytes "$ROOTDISK" 384 'SYSLINUX\0\0\0'
    export STUB_RC_lamboot_install=1
    lg_run --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"neither"* && "$output" == *"rollback --backup-dir"* ]]
}

@test "lamboot missing at phase 8 is never replaced by GRUB" {
    ! grep -q 'GRUB installed as fallback' "$MIG_TOOL"
}

@test "a distribution whose GRUB the tool can't install is refused before anything is written" {
    printf 'ID=alpine\n' > "$BATS_TEST_TMPDIR/os-release"
    export LG_TARGET_TREE="$BATS_TEST_TMPDIR/target"
    mkdir -p "$LG_TARGET_TREE/etc"
    cp "$BATS_TEST_TMPDIR/os-release" "$LG_TARGET_TREE/etc/os-release"
    printf 'UUID=1111-2222 / ext4 defaults 0 1\n' > "$LG_TARGET_TREE/etc/fstab"
    export STUB_UUID_vdb1=1111-2222
    export STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live" STUB_PARTS="$VDB 0\n${VDB}1 1" STUB_SIZE_vdb=3145728
    : > "$BATS_TEST_TMPDIR/dev/live"; : > "${VDB}1"
    lg_grub_disk "$VDB"
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --esp-size 64 --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -ne 0 ]
    [[ "$output" == *"alpine"* ]]
    ! grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
}
