#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: where the package manager can't remove GRUB's
# packages with shim kept, GRUB is disabled and the packages stay; files that a
# package update puts back are reported, and arming again disables them again.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

UBUNTU_SAYS='The following packages have unmet dependencies:
 shim-signed : Depends: grub-efi-amd64-signed (>= 1.204~) but it is not going to be installed
E: Unable to satisfy dependencies.'

remove_at_boot() {
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    grt_boot_ok
    grt_call grub_removal_boot_step
}

@test "apt's unmet dependency of shim disables GRUB and quotes apt" {
    grt_require_jq
    export STUB_SIM_FAIL="$UBUNTU_SAYS"
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    [[ "$stderr" == *"disabled"* ]]
    [[ "$stderr" == *"shim-signed : Depends: grub-efi-amd64-signed"* ]]
    [[ "$stderr" == *"grub-efi-amd64 grub-efi-amd64-signed"* ]]
    [ "$(jq -r .removal_mode "$(grt_armed_file)")" == disabled ]
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    ! grt_nvram_has 0003
    grep -q '^grub-efi-amd64-signed ' "$STUB_PKGS"
    ! grep -q '^MUTATE apt-get' "$STUB_LOG"
    f=$(grt_removal_file)
    [ "$(jq -r .result "$f")" == disabled ]
    [ "$(jq -r .removal_mode "$f")" == disabled ]
    grt_call grub_removal_status
    [[ "$output" == *"GRUB: disabled"* ]]
    [[ "$output" != *removed* ]]
    grt_call grub_removal_status_json
    [ "$(jq -r .state <<< "$output")" == disabled ]
    [[ "$(jq -r .mode_reason <<< "$output")" == *"shim-signed : Depends"* ]]
}

@test "a purge that would install BIOS GRUB instead disables, and says what it would install" {
    export STUB_SIM_EXTRA='Inst grub-pc (2.14-2ubuntu1 Ubuntu [amd64])'
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    [[ "$stderr" == *"would also install or change: grub-pc"* ]]
    [[ "$stderr" == *"disabled"* ]]
    [ "$(grt_mutations)" == 0 ] || ! grep -q '^MUTATE apt-get' "$STUB_LOG"
}

@test "a package manager that can't answer is a refusal that names the packages, not disabling" {
    export STUB_SIM_FAIL='E: Could not get lock /var/lib/dpkg/lock-frontend.'
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"grub-efi-amd64"* || "$stderr" == *"no package is removed"* ]]
    [[ "$stderr" == *"Could not get lock"* ]]
}

@test "what was armed as disabling never purges, although apt would by the next boot" {
    export STUB_SIM_FAIL="$UBUNTU_SAYS"
    grt_arm
    unset STUB_SIM_FAIL
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    grep -q '^grub-efi-amd64-signed ' "$STUB_PKGS"
    ! grep -q '^MUTATE apt-get' "$STUB_LOG"
}

@test "files an update put back are reported, a lone CSV as a boot risk, and arming disables them again" {
    export STUB_SIM_FAIL="$UBUNTU_SAYS"
    cp "$ESP/EFI/debian/BOOTX64.CSV" "$BATS_TEST_TMPDIR/csv"
    remove_at_boot
    grt_call grub_removal_status
    [[ "$output" != *"BACK since"* ]]
    cp "$BATS_TEST_TMPDIR/csv" "$ESP/EFI/debian/BOOTX64.CSV"
    grt_call grub_removal_status
    [[ "$output" == *"BACK since"* ]]
    [[ "$output" == *"EFI/debian/BOOTX64.CSV"* ]]
    [[ "$output" == *"unable to boot"* ]]
    printf 'put back\n' > "$ESP/EFI/debian/grubx64.efi"
    grt_nvram_add 0007 debian '\EFI\debian\shimx64.efi'
    grt_call grub_removal_status
    [[ "$output" == *"EFI/debian/grubx64.efi"* ]]
    [[ "$output" == *"Boot0007"* ]]
    [[ "$output" != *"unable to boot"* ]]
    printf 'bootAnother\n' > "$LAMBOOT_GRUB_BOOT_ID_FILE"
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ ! -e "$ESP/EFI/debian/BOOTX64.CSV" ]
    ! grt_nvram_has 0007
}

@test "with nothing put back, arming a disabled system again has nothing to do" {
    export STUB_SIM_FAIL="$UBUNTU_SAYS"
    remove_at_boot
    grt_arm
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"already disabled"* ]]
}
