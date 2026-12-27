#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: the boot paths that are left once GRUB is gone.
# With the firmware's entries lost, shim's fallback program makes entries from
# the CSV of each directory under \EFI, so the distribution's CSV goes and
# LamBoot's is written; \EFI\BOOT must not end in a GRUB that has no
# configuration.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

# The CSV as text: UCS-2 little endian with a byte order mark.
csv_text() { tail -c +3 "$1" | tr -d '\0'; }

remove_at_boot() {
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    grt_boot_ok
    grt_call grub_removal_boot_step
}

fake_grub() { printf 'sbat,1\ngrub,4,Free Software Foundation,grub,2.12 %s\n' "${2:-}" > "$1"; }

@test "the removal moves the distribution's CSV to the backup and writes LamBoot's" {
    remove_at_boot
    [ ! -e "$ESP/EFI/debian/BOOTX64.CSV" ]
    [ -e "$ESP/EFI/debian/shimx64.efi" ]
    [ "$(head -c 2 "$ESP/EFI/LamBoot/BOOTX64.CSV" | od -An -tx1 | tr -d ' ')" == fffe ]
    [ "$(csv_text "$ESP/EFI/LamBoot/BOOTX64.CSV")" == 'shimx64.efi,LamBoot,,This is the boot entry for LamBoot' ]
}

@test "arming writes no CSV, and a failed proof writes none either" {
    grt_arm
    [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/LamBoot/BOOTX64.CSV" ]
    printf 'bootAfterReboot\n' > "$LAMBOOT_GRUB_BOOT_ID_FILE"
    grt_call grub_removal_boot_step
    [ ! -e "$ESP/EFI/LamBoot/BOOTX64.CSV" ]
    [ -e "$ESP/EFI/debian/BOOTX64.CSV" ]
}

@test "rollback puts the distribution's CSV back and takes LamBoot's away" {
    before=$(grt_tree_sums "$ESP")
    remove_at_boot
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
}

@test "a GRUB copy beside shim at the fallback path is replaced with LamBoot, and rollback restores it" {
    fake_grub "$ESP/EFI/BOOT/grubx64.efi" copy
    before=$(grt_tree_sums "$ESP")
    remove_at_boot
    cmp "$ESP/EFI/BOOT/grubx64.efi" "$ESP/EFI/LamBoot/grubx64.efi"
    grep -q 'debian shim' "$ESP/EFI/BOOT/BOOTX64.EFI"
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
}

@test "shim at the fallback path without the fallback program gets LamBoot beside it" {
    rm "$ESP/EFI/BOOT/fbx64.efi"
    printf 'UEFI shim\n' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    before=$(grt_tree_sums "$ESP")
    remove_at_boot
    cmp "$ESP/EFI/BOOT/grubx64.efi" "$ESP/EFI/LamBoot/grubx64.efi"
    GRT_FLAGS="LAMBOOT_YES=1" grt_call grub_removal_rollback
    [ "$(grt_tree_sums "$ESP")" == "$before" ]
}

@test "GRUB itself at the fallback path is replaced with LamBoot's shim chain" {
    rm "$ESP/EFI/BOOT/fbx64.efi"
    fake_grub "$ESP/EFI/BOOT/BOOTX64.EFI" removable
    remove_at_boot
    cmp "$ESP/EFI/BOOT/BOOTX64.EFI" "$ESP/EFI/LamBoot/shimx64.efi"
    cmp "$ESP/EFI/BOOT/grubx64.efi" "$ESP/EFI/LamBoot/grubx64.efi"
}

@test "an unused GRUB copy beside LamBoot at the fallback path goes to the backup" {
    rm "$ESP/EFI/BOOT/fbx64.efi"
    cp "$ESP/EFI/LamBoot/lambootx64.efi" "$ESP/EFI/BOOT/BOOTX64.EFI"
    fake_grub "$ESP/EFI/BOOT/grubx64.efi" copy
    remove_at_boot
    [ ! -e "$ESP/EFI/BOOT/grubx64.efi" ]
}

@test "arming is refused when LamBoot's entry would load nothing" {
    rm "$ESP/EFI/LamBoot/grubx64.efi"
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"EFI/LamBoot/grubx64.efi"* ]]
    [ "$(grt_mutations)" == 0 ]
}

@test "the dry run names the CSV and the fallback files it would write" {
    fake_grub "$ESP/EFI/BOOT/grubx64.efi" copy
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would remove: EFI/debian/BOOTX64.CSV"* ]]
    [[ "$stderr" == *"would write: EFI/LamBoot/BOOTX64.CSV"* ]]
    [[ "$stderr" == *"would write: EFI/BOOT/grubx64.efi"* ]]
}

# The plan and status may promise a new LamBoot entry only where shim starts the
# fallback program.
no_remake() { [[ "$1" == *"no LamBoot entry is made again"* && "$1" != *"makes LamBoot's entry again"* ]]; }

@test "with LamBoot at the fallback path the dry run and status say no entry is made again" {
    cp "$ESP/EFI/LamBoot/lambootx64.efi" "$ESP/EFI/BOOT/BOOTX64.EFI"
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    no_remake "$stderr" || { echo "$stderr"; return 1; }
    [[ "$stderr" == *"EFI\\BOOT\\BOOTX64.EFI"* ]]
    remove_at_boot
    grt_call grub_removal_status
    no_remake "$output" || { echo "$output"; return 1; }
}

@test "shim at the fallback path without the fallback program makes no entry again, and the dry run says so" {
    rm "$ESP/EFI/BOOT/fbx64.efi"
    printf 'UEFI shim\n' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    no_remake "$stderr" || { echo "$stderr"; return 1; }
}

@test "with shim and the fallback program at the fallback path the entry is made again, armed or removed" {
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [[ "$stderr" == *"makes LamBoot's entry again"* ]] || { echo "$stderr"; return 1; }
    remove_at_boot
    grt_call grub_removal_status
    [[ "$output" == *"fallback program makes LamBoot's entry again"* ]] || { echo "$output"; return 1; }
}
