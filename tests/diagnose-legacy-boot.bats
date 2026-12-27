#!/usr/bin/env bats
# A machine started in Legacy mode needs no EFI System Partition, and one started
# under UEFI without its ESP mounted is told to mount it, not to convert.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    dc_isolate
    dc_prepare diagnose-fedora-201
    FSTAB="$BATS_TEST_TMPDIR/fx/root/etc/fstab"
    printf 'UUID=1111 / ext4 defaults 0 1\n' > "$FSTAB"
    printf 'detect_esp() { return 1; }\n' >> "$DC_OVERRIDES"
}

started_in_legacy_mode() { printf "_efi_sysfs_dir() { printf %%s '%s'; }\n" "$BATS_TEST_TMPDIR/none" >> "$DC_OVERRIDES"; }

scan() { run --separate-stderr lamboot-diagnose-driver --json --category boot_mode --category partition_table --category esp "$@"; }

@test "a BIOS machine with an MBR disk has the boot mode warning and nothing else" {
    started_in_legacy_mode
    dc_stub blkid "echo dos"
    scan
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(dc_fjq 'select(.status != "pass" and .status != "skip") | .id')" = boot_mode.uefi ] || { echo "$output" >&2; return 1; }
    [ "$(dc_fjq 'select(.id == "esp.mounted") | "\(.severity) \(.status)"')" = "info skip" ]
    [[ "$(dc_fjq 'select(.id == "esp.mounted") | .message')" == *"doesn't need one"* ]]
}

@test "a BIOS machine whose fstab names an unmounted ESP is warned, and told to mount it" {
    started_in_legacy_mode
    printf 'UUID=ABCD-1234 /boot/efi vfat umask=0077 0 1\n' >> "$FSTAB"
    scan
    [ "$(dc_fjq 'select(.id == "esp.mounted") | "\(.severity) \(.status)"')" = "warning warn" ] || { echo "$output" >&2; return 1; }
    [ "$(dc_fjq 'select(.id == "esp.mounted") | .remediation.command')" = "sudo mount /boot/efi" ]
}

@test "a UEFI machine is critical as before, with the mount fstab names as the command" {
    printf '# /boot/efi was on /dev/sda1\nUUID=ABCD-1234 /efi vfat umask=0077 0 1\n' >> "$FSTAB"
    scan
    [ "$status" -eq 2 ]
    [ "$(dc_fjq 'select(.id == "esp.mounted") | "\(.severity) \(.remediation.command)"')" = "critical sudo mount /efi" ] || { echo "$output" >&2; return 1; }
}

@test "a UEFI machine whose fstab names no ESP isn't offered to-uefi" {
    scan
    [ "$(dc_fjq 'select(.id == "esp.mounted") | "\(.severity) \(.remediation.command)"')" = "critical sudo lamboot-repair --finding esp.mounted" ] || { echo "$output" >&2; return 1; }
}

@test "a BIOS machine isn't warned that the UEFI tools are missing" {
    started_in_legacy_mode
    printf 'command() { case "$1 $2" in "-v efibootmgr"|"-v mokutil"|"-v sbverify") return 1 ;; esac; builtin command "$@"; }\n' >> "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --category prereq
    [ "$(dc_fjq 'select(.id | test("prereq.(efibootmgr|mokutil|sbverify)$")) | "\(.severity) \(.status)"' | sort | uniq -c | tr -s ' ')" = " 3 info skip" ] || { echo "$output" >&2; return 1; }
}

# offline_disk PARTTYPES PTTYPE: what _legacy_system makes of a scanned disk.
offline_disk() {
    dc_stub lsblk "printf '%b' '$1'"
    dc_stub blkid "echo $2"
    run bash -c 'source "$1"; LAMBOOT_OFFLINE_ACTIVE=1 LAMBOOT_OFFLINE_LOOP_DEV=/dev/loop9; _legacy_system' _ "$BATS_TEST_TMPDIR/lamboot-diagnose.under-test"
}

@test "a disk counts as a BIOS one only without an ESP and with an MBR table or a BIOS boot partition" {
    offline_disk '\n0x83\n' dos; [ "$status" -eq 0 ]
    offline_disk '\n21686148-6449-6e6f-744e-656564454649\n' gpt; [ "$status" -eq 0 ]
    offline_disk '\n0xef\n' dos; [ "$status" -ne 0 ]
    offline_disk '\n21686148-6449-6e6f-744e-656564454649\nc12a7328-f81f-11d2-ba4b-00a0c93ec93b\n' gpt; [ "$status" -ne 0 ]
    offline_disk '\n0fc63daf-8483-4772-8e79-3d69d8477de4\n' gpt; [ "$status" -ne 0 ]
}
