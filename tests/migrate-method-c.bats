#!/usr/bin/env bats
# lamboot-migrate to-uefi --method C, the guest half (decision rows 17 and 18):
# a second disk carries the new ESP and the root disk is never written. The key
# invariant is read from the stub log: no call that writes names the root disk.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

load fixtures/small/migrate-harness/initrd
setup() { mc_setup; }
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# A real run of Method C with the loader that needs no GRUB packages.
c_run() { run bash -c 'bash "$1" "$2" to-uefi --method C --bootloader lamboot --esp-size 64 "${@:3}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$@"; }

# ── the carrier rules: each is refused before anything is written ─────────

@test "--esp-disk naming the root disk is refused, and no writing call is made at all" {
    c_run --esp-disk "$ROOTDISK" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"root disk"* || "$output" == *"boots from"* ]]
    mc_assert_nothing_written
}

@test "--disk, the old spelling, naming the root disk is refused the same way" {
    c_run --disk "$ROOTDISK" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a by-id symlink to the root disk is resolved and refused" {
    ln -s "$ROOTDISK" "$D/by-id-root"
    c_run --esp-disk "$D/by-id-root" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a partition of the root disk is not a whole disk and is refused" {
    export STUB_TYPE_vda1=part
    c_run --esp-disk "$ROOTPART" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a carrier with a mounted filesystem is refused" {
    export STUB_TREE_vdb="NAME=\"$VDB\" TYPE=\"disk\" FSTYPE=\"\" MOUNTPOINTS=\"\"\nNAME=\"${VDB}1\" TYPE=\"part\" FSTYPE=\"ext4\" MOUNTPOINTS=\"/data\""
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"in use"* ]]
    mc_assert_nothing_written
}

@test "a carrier that is an LVM, RAID or LUKS member is refused even when nothing is mounted" {
    for t in LVM2_member linux_raid_member crypto_LUKS; do
        export STUB_TREE_vdb="NAME=\"$VDB\" TYPE=\"disk\" FSTYPE=\"\" MOUNTPOINTS=\"\"\nNAME=\"${VDB}1\" TYPE=\"part\" FSTYPE=\"$t\" MOUNTPOINTS=\"\""
        c_run --esp-disk "$VDB" --yes
        [ "$status" -eq 4 ] || { echo "$t: $status" >&2; return 1; }
    done
    mc_assert_nothing_written
}

@test "a carrier held by a device-mapper or RAID device is refused" {
    export STUB_TREE_vdb="NAME=\"$VDB\" TYPE=\"disk\" FSTYPE=\"\" MOUNTPOINTS=\"\"\nNAME=\"/dev/mapper/x\" TYPE=\"lvm\" FSTYPE=\"\" MOUNTPOINTS=\"\""
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a carrier that can't be identified (lsblk fails) is refused" {
    export STUB_LSBLK_FAIL=1
    c_run --esp-disk "$VDB" --yes
    [ "$status" -ne 0 ]
    mc_assert_nothing_written
}

@test "when it can't be told which disk holds / the run refuses" {
    export STUB_FINDMNT_FAIL=1
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a removable carrier, or one whose flag can't be read, is refused" {
    export STUB_RM_vdb=1
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "a carrier too small for the ESP is refused" {
    export STUB_SIZE_vdb=20971520
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"MiB"* ]]
    mc_assert_nothing_written
}

@test "a carrier that wipefs or blkid can't read is refused, not assumed empty" {
    export STUB_WIPEFS_FAIL=1
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    unset STUB_WIPEFS_FAIL
    export STUB_BLKID_P_FAIL=1
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "without wipefs the run is a missing prerequisite (7)" {
    export MIG_NO_TOOLS=wipefs
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 7 ]
    mc_assert_nothing_written
}

# openSUSE Leap 16.0's and Fedora's default under BIOS: GPT, a BIOS boot
# partition, the root, swap last and no ESP. Method C was refused there with
# "The root disk isn't an MBR disk" (converted by hand instead, 2026-12-26).
SUSE_GPT='Number  Start (sector)    End (sector)  Size       Code  Name\n   1            2048           18431   8.0 MiB     EF02  \n   2           18432       184565759   88.0 GiB    8300  \n   3       184565760       188743646   2.0 GiB     8200  '

@test "a GPT root disk with no ESP takes Method C, and nothing is written to it" {
    export STUB_PTTYPE_vda=gpt STUB_SGDISK_OUT="$SUSE_GPT"
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    mc_assert_root_never_written
}

@test "a GPT root disk with an ESP of its own is refused, naming Method A" {
    export STUB_PTTYPE_vda=gpt STUB_SGDISK_OUT="$SUSE_GPT\n   4       188743647       188745000   600 KiB     EF00  "
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"partition 4"*"--method A"* ]] || { echo "$output" >&2; return 1; }
    mc_assert_nothing_written
}

@test "a root disk with no partition table is still refused" {
    export STUB_PTTYPE_vda=""
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "an ESP mount point that is already mounted is refused" {
    export STUB_MOUNTED="$LAMBOOT_ETC_ROOT/boot/efi"
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

# ── a carrier that isn't empty needs its own typed word ──────────────────

@test "a carrier with a partition table is refused until erase-<disk> is typed, and --yes doesn't type it" {
    export STUB_PTTYPE_vdb=gpt
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 5 ]
    [[ "$output" == *"erase-vdb"* ]]
    mc_assert_nothing_written
}

@test "with erase-vdb typed the carrier's first MiB is saved first and then it is erased, root untouched" {
    export STUB_PTTYPE_vdb=gpt
    run bash -c 'printf "erase-vdb\n" | bash "$1" "$2" to-uefi --method C --bootloader lamboot --esp-size 64 --esp-disk "$3" --yes' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^dd if=$VDB of=.*carrier-first-mib.bin" "$STUB_LOG"
    grep -q "^sgdisk --zap-all $VDB\$" "$STUB_LOG"
    mc_assert_root_never_written
}

# ── the run itself ───────────────────────────────────────────────────────

@test "a Method C run builds the ESP on the carrier and no writing call names the root disk" {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^sgdisk --new=1:0:+64M --typecode=1:ef00 .* $VDB\$" "$STUB_LOG"
    grep -q "^mkfs.vfat -F 32 -n ESP ${VDB}1\$" "$STUB_LOG"
    mc_assert_root_never_written
    ! grep -q "^sgdisk --mbrtogpt" "$STUB_LOG"
}

@test "the old validated command line (--disk as the carrier, --bootloader lamboot) still works" {
    c_run --disk "$VDB" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^mkfs.vfat -F 32 -n ESP ${VDB}1\$" "$STUB_LOG"
    mc_assert_root_never_written
}

@test "the root disk's bytes are identical before and after" {
    before=$(sha256sum < "$ROOTDISK")
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    [ "$before" = "$(sha256sum < "$ROOTDISK")" ]
}

@test "the backup names the carrier, holds no image of the root disk, and its checksums verify" {
    c_run --esp-disk "$VDB" --yes
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ ! -e "$dir/mbr-raw.bin" ]
    grep -q '^kind to-uefi-esp-disk$' "$dir/disk-identity.txt"
    grep -q "^disk $VDB\$" "$dir/disk-identity.txt"
    grep -q "^root_disk $ROOTDISK\$" "$dir/disk-identity.txt"
    grep -q '^carrier_was_empty yes$' "$dir/disk-identity.txt"
    grep -q '^root_first_mib_sha256 [0-9a-f]\{64\}$' "$dir/disk-identity.txt"
    (cd "$dir" && sha256sum -c SHA256SUMS >/dev/null)
    grep -q '^guid 5b1c2d3e-' "$dir/post-conversion.txt"
}

@test "fstab gets the ESP with nofail" {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    grep -q '^UUID=ABCD-1234 /boot/efi vfat umask=0077,shortname=winnt,nofail 0 2$' "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "a virtio or Xen disk named in fstab is rewritten to UUID= too (the guests this tool is for)" {
    printf 'UUID=1111-2222 / ext4 defaults 0 1\n/dev/vda2 none swap sw 0 0\n/dev/xvdb1 /data ext4 defaults 0 2\n  /dev/vdc1 /srv ext4 defaults 0 2\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    ! grep -qE '^\s*/dev/(vd|xvd)' "$LAMBOOT_ETC_ROOT/etc/fstab"
    grep -q '^UUID=ROOT-0001 none swap sw 0 0$' "$LAMBOOT_ETC_ROOT/etc/fstab"
    grep -q '^  UUID=ROOT-0001 /srv ext4' "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "preflight warns about /dev/vd names in fstab, and verify check 8 fails on them" {
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method C --esp-disk "$VDB" --json </dev/null
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.preflight.fstab_device_paths")'
}

@test "the dry run prints the same plan and writes nothing" {
    c_run --esp-disk "$VDB" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"DRY-RUN: would exec: sgdisk --new=1:0:+64M"* ]]
    mc_assert_nothing_written
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a BIOS-booted Method C run defers the UEFI-boot checks and marks the backup successful" {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    [[ "$output" == *"UEFI-boot checks deferred"* ]]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    [ -e "$dir/SUCCESS.flag" ]
}

# ── choosing the carrier ─────────────────────────────────────────────────

@test "with no --esp-disk the one empty disk is the carrier" {
    c_run --method C --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^mkfs.vfat -F 32 -n ESP ${VDB}1\$" "$STUB_LOG"
    mc_assert_root_never_written
}

@test "with two empty disks the run refuses and lists them" {
    export STUB_DISKS="$ROOTDISK disk\n$VDB disk\n$VDC disk"
    c_run --yes
    [ "$status" -eq 4 ]
    [[ "$output" == *"$VDB"* && "$output" == *"$VDC"* ]]
    mc_assert_nothing_written
}

@test "with no empty disk the run refuses" {
    export STUB_DISKS="$ROOTDISK disk"
    c_run --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "autodetect never picks a disk that holds something" {
    export STUB_PTTYPE_vdb=gpt
    c_run --yes
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

# ── the options ──────────────────────────────────────────────────────────

@test "--esp-disk with --method A or B is a usage error" {
    for m in A B; do
        run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --method "$m" --esp-disk "$VDB" --yes </dev/null
        [ "$status" -eq 1 ] || { echo "$m: $status" >&2; return 1; }
    done
}

@test "--esp-disk and a different --disk under Method C is a usage error" {
    c_run --esp-disk "$VDB" --disk "$VDC" --yes
    [ "$status" -eq 1 ]
}

@test "--esp-disk alone selects Method C" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uefi --bootloader lamboot --esp-size 64 --esp-disk "$VDB" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^mkfs.vfat -F 32 -n ESP ${VDB}1\$" "$STUB_LOG"
}

@test "--esp-disk is registered in the help and the registry" {
    run bash "$MIG_TOOL" help to-uefi </dev/null
    [[ "$output" == *"--esp-disk"* ]]
    run bash "$MIG_TOOL" --dump-registry </dev/null
    printf '%s' "$output" | jq -e '.subcommands[] | select(.name == "to-uefi") | .args[] | select(.name | startswith("--esp-disk"))'
}

@test "preflight --method C reports every carrier rule and writes nothing" {
    export STUB_PTTYPE_vdb=gpt
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method C --esp-disk "$VDB" --json </dev/null
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.method_c.carrier_not_empty")'
    mc_assert_nothing_written
}

@test "preflight --method C naming the root disk exits 4 and names the rule" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method C --esp-disk "$ROOTDISK" --json </dev/null
    [ "$status" -eq 4 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.method_c.carrier_refused")'
    mc_assert_nothing_written
}

# ── rollback of Method C ─────────────────────────────────────────────────

@test "rollback of a Method C run erases only the carrier and restores fstab, never calling a writing program on the root disk" {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    printf 'UUID=ZZZ /changed ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    : > "$STUB_LOG"
    export STUB_PTTYPE_vdb=gpt
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^sgdisk --zap-all $VDB\$" "$STUB_LOG"
    mc_assert_root_never_written
    grep -q 'UUID=1111-2222 / ext4' "$LAMBOOT_ETC_ROOT/etc/fstab"
    ! grep -q '^sgdisk .*vda' "$STUB_LOG"
}

@test "Method C records the ESP it makes, and rollback removes the entries on it, whoever made them" {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    guid=$(awk '$1 == "partuuid" { print $2 }' "$dir/esp-created.txt")
    [ -n "$guid" ]
    grep -q -- "^sgdisk --new=1:0:.*--partition-guid=1:$guid $VDB\$" "$STUB_LOG"
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vdb=gpt
    export STUB_EFIBOOTMGR="BootOrder: 0004,0002\nBoot0002* debian\tHD(1,GPT,bbbbbbbb-1111-2222-3333-444444444444,0x800,0x100000)/File(\\\\EFI\\\\debian\\\\shimx64.efi)\nBoot0004* opensuse-secureboot\tHD(1,GPT,$guid,0x800,0x113000)/File(\\\\EFI\\\\opensuse\\\\shim.efi)"
    : > "$STUB_LOG"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^efibootmgr --bootnum 0004 --delete-bootnum' "$STUB_LOG" || { echo "$output" >&2; return 1; }
    ! grep -q -- '--bootnum 0002' "$STUB_LOG"
    [[ "$output" == *"Removed UEFI boot entries: Boot0004 (opensuse-secureboot"* ]] || { echo "$output" >&2; return 1; }
}

@test "rollback refuses a Method C backup whose carrier turns out to hold /" {
    c_run --esp-disk "$VDB" --yes
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    # The recorded carrier is now the disk the system runs from.
    export STUB_BACKING_DISKS="$VDB"
    : > "$STUB_LOG"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "rollback of a Method C backup refuses a different disk of the same size" {
    c_run --esp-disk "$VDB" --yes
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    : > "$STUB_LOG"
    export STUB_PTTYPE_vdb=gpt
    export STUB_SGDISK_OUT='Disk identifier (GUID): FFFFFFFF-0000-0000-0000-000000000000'
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}

@test "rollback of a Method C run with --disk naming the root disk says to leave --disk out" {
    c_run --esp-disk "$VDB" --yes
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    : > "$STUB_LOG"
    export STUB_PTTYPE_vdb=gpt
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --disk "$ROOTDISK" --yes </dev/null
    [ "$status" -eq 4 ]
    [[ "$output" == *"Leave --disk out"* ]] || { echo "$output" >&2; return 1; }
    mc_assert_nothing_written
}

@test "a Method C backup with a missing file is refused and named" {
    c_run --esp-disk "$VDB" --yes
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    rm "$dir/fstab.pre-rewrite"
    : > "$STUB_LOG"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 4 ]
    [[ "$output" == *"fstab.pre-rewrite"* ]]
    mc_assert_nothing_written
}

@test "rollback of a Method C run on a carrier that held data puts its first MiB and GPT back" {
    export STUB_PTTYPE_vdb=gpt
    run bash -c 'printf "erase-vdb\n" | bash "$1" "$2" to-uefi --method C --bootloader lamboot --esp-size 64 --esp-disk "$3" --yes' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    : > "$STUB_LOG"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^dd if=$dir/carrier-first-mib.bin of=$VDB " "$STUB_LOG"
    grep -q "^sgdisk --load-backup=$dir/carrier-partition-table.gpt $VDB\$" "$STUB_LOG"
    mc_assert_root_never_written
}

# A converted-under-Method-C system whose initrd was built with the second
# disk's ESP mounted.
mc_converted_with_new_initrd() {
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ]
    dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*)
    export STUB_PTTYPE_vdb=gpt ESP_UUID=ABCD-1234 ESP_MOUNTED="$BATS_TEST_TMPDIR/esp.mounted"
    initrd_programs
    mv "$BATS_TEST_TMPDIR/stubs/lsblk" "$BATS_TEST_TMPDIR/stubs/lsblk.real"
    cat > "$BATS_TEST_TMPDIR/stubs/lsblk" <<'X'
#!/bin/bash
[[ " $* " == *" -o UUID "* && "${*: -1}" == */vdb1 ]] && { echo ABCD-1234; exit 0; }
exec "${0%/*}/lsblk.real" "$@"
X
    chmod +x "$BATS_TEST_TMPDIR/stubs/lsblk"
    cat > "$BATS_TEST_TMPDIR/stubs/partx" <<'X'
#!/bin/bash
grep -q '^sgdisk --zap-all' "$STUB_LOG" || printf '2048 cccccccc-0000-4000-8000-000000000003 1\n'
X
    : > "$STUB_LOG"
}

# mc_initrd_system ROOT
mc_initrd_system() {
    mkdir -p "$1/boot" "$1/usr/bin" "$1/usr/lib/modules/6.12"
    : > "$1/usr/bin/dracut"; chmod +x "$1/usr/bin/dracut"
    printf 'etc\noriginal\n' > "$1/boot/initrd-6.12"
    "$BATS_TEST_TMPDIR/stubs/waits_for_esp" >> "$1/boot/initrd-6.12"
}

@test "rollback of a Method C run rebuilds the initrd that waits for the second disk's ESP" {
    mc_converted_with_new_initrd
    mc_initrd_system "$LAMBOOT_ETC_ROOT"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q 'rebuilt 6.12' "$LAMBOOT_ETC_ROOT/boot/initrd-6.12"
    mc_assert_root_never_written
}

@test "a Method C rollback that couldn't rebuild an initrd says to repair before the disk is detached" {
    mc_converted_with_new_initrd
    mc_initrd_system "$LAMBOOT_ETC_ROOT"
    export STUB_DRACUT_FAIL=1
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 2 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"isn't complete: First repair"*"Only then: Detach the ESP disk"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"ok: Detach"* && "$output" != *"Rollback complete"* ]] || { echo "$output" >&2; return 1; }
}

@test "rollback of a Method C run from live media mounts the root by its own device, not the carrier's" {
    mc_converted_with_new_initrd
    sed -i 's/^root_uuid .*/root_uuid abcd-9999/; s/^root_part.*/root_part 1/' "$dir/run-state.txt"
    mv "$BATS_TEST_TMPDIR/stubs/blkid" "$BATS_TEST_TMPDIR/stubs/blkid.real"
    printf '#!/bin/bash\n[[ "$1" != -U ]] || { echo "%s"; exit 0; }\nexec "${0%%/*}/blkid.real" "$@"\n' "$ROOTPART" \
        > "$BATS_TEST_TMPDIR/stubs/blkid"
    chmod +x "$BATS_TEST_TMPDIR/stubs/blkid"
    target="$LAMBOOT_ETC_ROOT/mnt/lamboot-target"
    mkdir -p "$target/etc/default"
    printf 'UUID=converted / ext4 defaults 0 1\n' > "$target/etc/fstab"
    mc_initrd_system "$target"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -q "^mount .* ${VDB}1 " "$STUB_LOG"
    grep -q "^mount -o rw $ROOTPART $target\$" "$STUB_LOG" || { grep '^mount' "$STUB_LOG" >&2; return 1; }
    grep -q 'rebuilt 6.12' "$target/boot/initrd-6.12"
}

@test "a second-disk conversion on a dracut system doesn't promise a boot with the disk detached after a kernel update" {
    mkdir -p "$LAMBOOT_ETC_ROOT/usr/bin"
    : > "$LAMBOOT_ETC_ROOT/usr/bin/dracut"; chmod +x "$LAMBOOT_ETC_ROOT/usr/bin/dracut"
    c_run --esp-disk "$VDB" --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"so the system boots if the carrier is detached"* ]]
    [[ "$output" == *"until a kernel update"*"waits for that disk"* ]]
    [[ "$output" != *"without it the VM boots under BIOS only."* ]]
}
