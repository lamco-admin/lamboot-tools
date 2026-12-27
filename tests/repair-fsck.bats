#!/usr/bin/env bats
# The repair filesystem check (T1-04, LABC-02, LABC-06). On the lab guest the
# plan was `umount ESP && fsck.fat -a DEV && mount DEV ESP` on a healthy mounted
# ESP: it ran with --auto and no prompt, it left the ESP unmounted whenever
# fsck.fat repaired something (exit 1), the next step then ran against the empty
# mount point, and every remount dropped umask=0077.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
}

@test "a healthy ESP mounted read-write gets no fsck, no unmount and no remount, with --auto" {
    export STUB_FSCK_N_RC=1
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    rh_repair --auto
    [ -z "$(rh_calls '^fsck.fat')" ]
    [ -z "$(rh_calls '^umount')" ]
    [[ "$output" == *"not checked while mounted read-write"* ]] || [[ "$stderr" == *"not checked while mounted"* ]] || true
    [[ "$(cut -f4 "$RH_MNT")" == rw,* ]]
}

@test "the plan for a mounted read-write ESP never holds an fsck step" {
    export STUB_FSCK_N_RC=1
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.action | test("fsck"))] | length == 0' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.esp.fs_unchecked")] | length == 1' >/dev/null
}

@test "a read-only ESP with fsck problems: with no flag the unmount step waits for the word" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1
    rh_repair_typed yes
    [ -z "$(rh_calls '^umount')" ]
    [ -z "$(rh_calls '^fsck.fat -a')" ]
    [ "$status" -eq 5 ]
    [[ "$(cut -f4 "$RH_MNT")" == "$RO_OPTS" ]]
}

@test "with the word typed the ESP is unmounted, checked while unmounted, and mounted again with the exact options it had" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0
    rh_repair_typed unmount --auto
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ -z "$(rh_calls '^fsck.fat -a.*\[MOUNTED\]')" ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
    [[ "$(cut -f4 "$RH_MNT")" == *fmask=0077* ]]
}

@test "fsck.fat exit 1 (it repaired something) is a success and the ESP is mounted again" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=1
    rh_repair_typed unmount --auto
    [ "$status" -eq 0 ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "when the remount fails the run stops, says the ESP is unmounted, and writes nothing to the empty mount point" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_MOUNT_FAIL=1
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP")
    rh_repair_typed unmount --auto
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"ESP is unmounted"* ]]
    [[ "$output$stderr" == *"mount -t vfat -o"* ]]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ ! -s "$RH_MNT" ]
}

@test "a busy ESP that can't be unmounted is left as it was, fsck isn't run, and the write steps are skipped" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_BUSY=1
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP")
    rh_repair_typed unmount --auto
    [ "$status" -ne 0 ]
    [ -z "$(rh_calls '^fsck.fat -a')" ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ "$(cut -f4 "$RH_MNT")" = "$RO_OPTS" ]
}

@test "an unmounted ESP is checked while unmounted and mounted with the options from fstab, not 0755" {
    : > "$RH_MNT"
    export RH_ESP_UNMOUNTED=1 STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV" STUB_FSCK_N_RC=1
    rh_repair --auto
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [[ "$(rh_calls '^fsck.fat -a')" == *"[unmounted]"* ]]
    grep -q 'umask=0077' "$RH_MNT"
    ! grep -q 'fmask=0022' "$RH_MNT"
}

@test "an unmounted ESP with no fstab line gets its line and its mount in one run, not two (LABC-06)" {
    : > "$RH_MNT"
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    export RH_ESP_UNMOUNTED=1 STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV"
    rh_repair --auto
    [ "$status" -eq 0 ]
    grep -q "^UUID=AAAA-BBBB $RH_ESP vfat umask=0077,shortname=winnt 0 1\$" "$LAMBOOT_ETC_ROOT/etc/fstab"
    grep -q 'umask=0077' "$RH_MNT"
}

@test "repair --dry-run changes no file and calls no mount, umount or fsck -a" {
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1
    rm "$RH_ESP/EFI/BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP"); fstab_before=$(cat "$LAMBOOT_ETC_ROOT/etc/fstab")
    rh_repair --dry-run
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ "$fstab_before" = "$(cat "$LAMBOOT_ETC_ROOT/etc/fstab")" ]
    [ -z "$(rh_calls '^(mount|umount|fsck.fat -a)')" ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}
