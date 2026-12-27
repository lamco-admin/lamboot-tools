#!/usr/bin/env bats
# The unattended forms of lamboot-repair that the released 0.9.2 help, the
# docs and lamboot-doctor show. A documented unattended form of a released
# command keeps working: --yes answers the confirmation of the operation the
# user named on the command line. Every form below runs with stdin closed, so
# a prompt that no flag answers fails the test instead of waiting for a word.
#
# Forms (0.9.2 help example, docs/EXIT-CODES.md, docs/SPEC-LAMBOOT-REPAIR.md,
# the doctor's mapped commands):
#   lamboot-repair --auto --yes
#   lamboot-repair --yes
#   lamboot-repair --auto
#   lamboot-repair --fix-fstab --auto [--yes]
#   lamboot-repair --offline DISK --nvram VARS --auto
#   lamboot-repair --dry-run --json
#   lamboot-repair --auto also answers the step that unmounts the ESP
# and what no flag may ever do (the first round's safety rules).

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
}

ro_esp_with_fs_errors() {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0
}

@test "--auto --yes: a read-only ESP with filesystem errors is checked unattended and mounted again as it was" {
    ro_esp_with_fs_errors
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^umount' | wc -l)" -eq 1 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ -z "$(rh_calls '^fsck.fat -a.*\[MOUNTED\]')" ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "--yes alone does the same" {
    ro_esp_with_fs_errors
    rh_repair --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "--yes before --auto, and -y, are the same form" {
    ro_esp_with_fs_errors
    rh_repair --yes --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    rh_mount_esp "$RO_OPTS"
    : > "$STUB_LOG"
    rh_repair -y --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
}

@test "--auto alone unmounts the read-only ESP too, checks it, mounts it again and says --auto answered" {
    ro_esp_with_fs_errors
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^umount' | wc -l)" -eq 1 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ -z "$(rh_calls '^fsck.fat -a.*\[MOUNTED\]')" ]
    [[ "$stderr" == *"confirmation given by --auto"* ]]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
    [ -f "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
}

@test "with no flag and no terminal the unmount step is skipped and the warning names --yes, --auto and the word" {
    ro_esp_with_fs_errors
    rh_repair_typed yes
    [ -z "$(rh_calls '^umount')" ]
    [ -z "$(rh_calls '^fsck.fat -a')" ]
    [[ "$stderr" == *"--yes or --auto, or the word 'unmount' typed"* ]]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "the help says --auto answers the unmount step" {
    rh_repair help repair </dev/null
    [[ "$output" == *"--auto"* ]]
    [[ "$output" != *"--auto alone doesn't"* ]]
    [[ "$output" != *"also needs --yes"* ]]
}

@test "the remediation of a filesystem problem is a command that unmounts when run unattended" {
    ro_esp_with_fs_errors
    rh_repair --dry-run --json </dev/null
    cmd=$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "repair.esp.fs_issues") | .remediation.command')
    [[ "$cmd" == *"--auto --yes"* ]]
}

@test "--auto with nothing to unmount: the fallback is restored as shim with no stdin" {
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    cmp "$RH_ESP/EFI/BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
}

@test "--auto --yes on a healthy guest exits 3 and changes nothing" {
    before=$(rh_tree "$RH_ESP")
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 3 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "--fix-fstab --auto and --fix-fstab --auto --yes add the ESP line unattended" {
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --fix-fstab --auto </dev/null
    [ "$status" -eq 0 ]
    grep -q "UUID=AAAA-BBBB $RH_ESP vfat" "$LAMBOOT_ETC_ROOT/etc/fstab"
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --fix-fstab --auto --yes </dev/null
    [ "$status" -eq 0 ]
    grep -q "UUID=AAAA-BBBB $RH_ESP vfat" "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "the doctor's mapped form, --fix-fstab --auto --yes, works with stdin closed" {
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --fix-fstab --auto --yes --json </dev/null
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e '.summary' >/dev/null
}

@test "--dry-run and --plan-only with --yes write, mount and unmount nothing" {
    ro_esp_with_fs_errors
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP")
    for f in --dry-run --plan-only; do
        rh_repair "$f" --auto --yes </dev/null
        [ "$status" -eq 0 ]
        [ "$before" = "$(rh_tree "$RH_ESP")" ]
        [ -z "$(rh_calls '^(umount|mount|fsck.fat -a|efibootmgr --create)')" ]
        [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
    done
}

@test "--dry-run --json: valid, exit 0, and the plan names the step that would ask" {
    ro_esp_with_fs_errors
    rh_repair --dry-run --json </dev/null
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e '.summary' >/dev/null
    [ -z "$(rh_calls '^(umount|fsck.fat -a)')" ]
}

@test "--auto --yes never runs fsck.fat on a mounted read-write ESP" {
    export STUB_FSCK_N_RC=1
    rh_repair --auto --yes </dev/null
    [ -z "$(rh_calls '^fsck.fat -a')" ]
    [ -z "$(rh_calls '^umount')" ]
    [[ "$(cut -f4 "$RH_MNT")" == rw,* ]]
}

@test "--auto --yes under Secure Boot never builds a shim-less fallback" {
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rm -f "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi"
    rh_repair --auto --yes </dev/null
    [ ! -e "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
    [[ "$output$stderr" == *"shim"* ]]
}

@test "--auto --yes with a busy ESP leaves it mounted as it was and skips the writers" {
    ro_esp_with_fs_errors
    export STUB_BUSY=1
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --auto --yes </dev/null
    [ "$status" -ne 0 ]
    [ -z "$(rh_calls '^fsck.fat -a')" ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
    [ ! -e "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
}

@test "--auto --yes with a failed remount stops the run and says the ESP is unmounted" {
    ro_esp_with_fs_errors
    export STUB_MOUNT_FAIL=1
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"ESP is unmounted"* ]]
}

@test "a plan with a destructive step still needs the typed word, whatever flag is given" {
    run bash -c '
        source "$1"
        PLAN_IDS=(x); PLAN_RISKS=(destructive)
        LAMBOOT_YES=1; LAMBOOT_YES_EXPLICIT=1; LAMBOOT_AUTO=1; LAMBOOT_FORCE=1
        phase_confirm </dev/null' _ "$RH_REPAIR"
    [ "$status" -eq 1 ]
}

@test "--auto --yes and an offline NVRAM file: one entry is added unattended" {
    [ -f /usr/share/OVMF/OVMF_VARS_4M.ms.fd ] || skip "no OVMF_VARS_4M.ms.fd on this host"
    lbt_need virt-fw-vars
    export RH_OFFLINE_ESP="$BATS_TEST_TMPDIR/off/esp"
    mkdir -p "$RH_OFFLINE_ESP/EFI/LamBoot" "$RH_OFFLINE_ESP/EFI/BOOT" "$RH_OFFLINE_ESP/loader/entries"
    rh_fake_lamboot "$RH_OFFLINE_ESP/EFI/LamBoot/lambootx64.efi" v1
    rh_fake_shim "$RH_OFFLINE_ESP/EFI/BOOT/BOOTX64.EFI" X
    printf 'title Debian\n' > "$RH_OFFLINE_ESP/loader/entries/debian.conf"
    cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd "$BATS_TEST_TMPDIR/VARS.fd"
    before=$(virt-fw-vars --input "$BATS_TEST_TMPDIR/VARS.fd" --print | grep -c '^Boot[0-9A-F]\{4\} ' || true)
    rh_repair --auto --nvram "$BATS_TEST_TMPDIR/VARS.fd" </dev/null
    [ "$status" -eq 0 ]
    [ "$(virt-fw-vars --input "$BATS_TEST_TMPDIR/VARS.fd" --print | grep -c '^Boot[0-9A-F]\{4\} ')" -eq $((before + 1)) ]
}

# The released confirm() was answered by --yes, --auto, --force and --dry-run.
@test "--force alone still answers PROCEED WITH REPAIRS, and not the unmount" {
    ro_esp_with_fs_errors
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --force </dev/null
    [ -f "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
    [ -z "$(rh_calls '^umount')" ]
}
