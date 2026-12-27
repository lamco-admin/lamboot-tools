#!/usr/bin/env bats
# lamboot-migrate verify and status: a check that can't be evaluated is not a
# failure and not a pass, and the ESP check no longer depends on sgdisk
# (LAB-02, T1-22).

load fixtures/small/migrate-harness/helpers

LAB="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02"

setup() {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    # A healthy UEFI guest: GPT root disk, ESP vfat at the mount point, one entry.
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/sda2" STUB_BACKING_DISKS=/dev/sda
    : > "$STUB_ROOT_SOURCE"
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    export STUB_LSBLK_P="$LAB/fedora45.lsblk-P"
    export MIG_NO_TOOLS="sgdisk"
}

teardown() {
    chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true
}

finding_status() {
    printf '%s' "$output" | jq -r --arg id "$1" '[.findings[] | select(.id == $id)][0].status'
}

# ── LAB-02 ───────────────────────────────────────────────────────────────

@test "check 3 finds the ESP on each lab guest that reported none, with no sgdisk installed" {
    for vm in arch ubuntu fedora45 fedora43; do
        export STUB_LSBLK_P="$LAB/$vm.lsblk-P"
        run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
        [ "$(finding_status migrate.verify.esp_partition)" = "pass" ] || { echo "$vm: $output" >&2; return 1; }
    done
}

@test "a healthy guest with no sgdisk passes all 12 checks (the lab guests failed on check 3 and 12)" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq '[.findings[] | select(.status == "fail")] | length')" -eq 0 ]
}

@test "when lsblk knows no partition types and sgdisk is missing verify says so and exits 7" {
    export STUB_LSBLK_P="$BATS_TEST_TMPDIR/untyped.lsblk-P"
    printf 'NAME="/dev/sda" TYPE="disk" PARTTYPE="" PKNAME=""\nNAME="/dev/sda1" TYPE="part" PARTTYPE="" PKNAME="/dev/sda"\n' > "$STUB_LSBLK_P"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify </dev/null
    [ "$status" -eq 7 ]
    [[ "$output" == *"sgdisk isn't installed"* ]]
    [[ "$output" != *"No ESP partition found"* ]]
}

@test "with untyped lsblk output sgdisk is the fallback when it is there" {
    export STUB_LSBLK_P="$BATS_TEST_TMPDIR/untyped.lsblk-P"
    printf 'NAME="/dev/sda" TYPE="disk" PARTTYPE="" PKNAME=""\nNAME="/dev/sda1" TYPE="part" PARTTYPE="" PKNAME="/dev/sda"\n' > "$STUB_LSBLK_P"
    export MIG_NO_TOOLS="" STUB_SGDISK_OUT='Number  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1230847   600.0 MiB   EF00  EFI System Partition'
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.esp_partition)" = "pass" ]
}

@test "a system with typed partitions and no ESP type still gets the critical finding" {
    export STUB_LSBLK_P="$BATS_TEST_TMPDIR/noesp.lsblk-P"
    printf 'NAME="/dev/sda" TYPE="disk" PARTTYPE="" PKNAME=""\nNAME="/dev/sda1" TYPE="part" PARTTYPE="0fc63daf-8483-4772-8e79-3d69d8477de4" PKNAME="/dev/sda"\n' > "$STUB_LSBLK_P"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 2 ]
    [ "$(finding_status migrate.verify.esp_partition)" = "fail" ]
}

# ── T1-22 ────────────────────────────────────────────────────────────────

@test "check 12 accepts a shim-chained fallback (BOOTX64.EFI is the distro shim)" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.fallback_identity)" = "pass" ]
}

@test "check 12 knows systemd-boot, rEFInd and Limine as installed loaders, and never the fallback itself" {
    local where
    for where in systemd/systemd-bootx64.efi refind/refind_x64.efi limine/limine_x64.efi arch-limine/BOOTX64.EFI; do
        migrate_fake_pe "$ESP/EFI/BOOT/BOOTX64.EFI" "other-$where"
        run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
        [ "$(finding_status migrate.verify.fallback_identity)" = "fail" ] || { echo "$where: matched itself" >&2; return 1; }
        mkdir -p "$ESP/EFI/${where%/*}"
        cp "$ESP/EFI/BOOT/BOOTX64.EFI" "$ESP/EFI/$where"
        run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
        [ "$(finding_status migrate.verify.fallback_identity)" = "pass" ] || { echo "$where: $output" >&2; return 1; }
        rm "$ESP/EFI/$where"
    done
}

@test "check 12 still fails a fallback that matches no installed loader" {
    migrate_fake_pe "$ESP/EFI/BOOT/BOOTX64.EFI" stale
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 2 ]
    [ "$(finding_status migrate.verify.fallback_identity)" = "fail" ]
}

@test "an ESP this user can't read gives skips and exit 7, not 'no bootloader' failures" {
    chmod 000 "$ESP"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    chmod 755 "$ESP"
    [ "$status" -eq 7 ]
    [ "$(finding_status migrate.verify.pe32_bootloader)" = "skip" ]
    [ "$(finding_status migrate.verify.fallback_path)" = "skip" ]
    [ "$(echo "$output" | jq '[.findings[] | select(.status == "fail")] | length')" -eq 0 ]
}

@test "verify says it was not a pass when checks couldn't be evaluated" {
    chmod 000 "$ESP"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify </dev/null
    chmod 755 "$ESP"
    [ "$status" -eq 7 ]
    [[ "$output" == *"not a pass"* ]]
    [[ "$output" != *"All 12 verification checks passed"* ]]
}

@test "human output lists every check, not only the count" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify </dev/null
    [ "$status" -eq 0 ]
    for n in 1 2 3 4 5 6 7 8 9 12; do
        [[ "$output" == *"Check $n:"* ]] || { echo "check $n missing" >&2; return 1; }
    done
}

@test "check 7 reads the PE header itself: a file that isn't PE32+ is refused even with no 'file' command" {
    printf 'not an efi binary at all' > "$ESP/EFI/fedora/shimx64.efi"
    printf 'not an efi binary at all' > "$ESP/EFI/fedora/grubx64.efi"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.pe32_bootloader)" = "fail" ]
}

@test "check 7 passes on a real PE32+ image" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.pe32_bootloader)" = "pass" ]
}

@test "check 5 with no efibootmgr is not evaluated, not passed" {
    export MIG_NO_TOOLS="sgdisk efibootmgr"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$status" -eq 7 ]
    [ "$(finding_status migrate.verify.efibootmgr)" = "skip" ]
}

@test "check 2 doesn't default to /dev/sda when the root disk can't be found" {
    export STUB_FINDMNT_FAIL=1
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.gpt)" = "skip" ]
}

@test "check 11 runs the same checks rollback makes: an old backup without disk-identity.txt fails it" {
    dir=$(migrate_to_uefi_backup "$(migrate_fake_disk vdb)")
    rm "$dir/disk-identity.txt"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.rollback_ready)" = "fail" ]
    [[ "$output" == *"disk-identity.txt"* ]]
}

@test "check 11 passes for a complete backup" {
    dir=$(migrate_to_uefi_backup "$(migrate_fake_disk vdb)")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    [ "$(finding_status migrate.verify.rollback_ready)" = "pass" ]
    [ "$(finding_status migrate.verify.backup_manifest)" = "pass" ]
}

@test "status says 'unknown', not 'none', when the ESP can't be read" {
    chmod 000 "$ESP"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" status </dev/null
    chmod 755 "$ESP"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Installed bootloaders: unknown"* ]]
    [[ "$output" != *"Installed bootloaders: none"* ]]
}

@test "status reads the partition table type from lsblk" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" status </dev/null
    [[ "$output" == *"(gpt)"* ]]
}
