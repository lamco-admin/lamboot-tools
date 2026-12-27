#!/usr/bin/env bats
# lamboot-migrate and lamboot-diagnose after GRUB was disabled: the mode is
# named, and files a package update put back are a finding.

load fixtures/small/migrate-grub-harness/helpers

setup() {
    mgr_setup
    export STUB_SIM_FAIL=' shim-signed : Depends: grub-efi-amd64-signed but it is not going to be installed'
}

disable_at_boot() {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    grt_boot_ok
    grt_call grub_removal_boot_step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
}

@test "arming where shim needs GRUB's package says disabled, with apt's words" {
    mgr_run to-lamboot --remove-grub
    [ "$status" -eq 0 ] || { echo "$stderr"; false; }
    [[ "$stderr" == *"is disabled after the next boot"* ]]
    [[ "$stderr" == *"shim-signed : Depends: grub-efi-amd64-signed"* ]]
    [[ "$stderr" != *"GRUB is removed automatically"* ]]
}

@test "status says disabled, and names what an update put back" {
    disable_at_boot
    mgr_run status
    [[ "$stderr$output" == *"GRUB removal: disabled"* ]]
    printf 'shimx64.efi,debian,,x\n' > "$ESP/EFI/debian/BOOTX64.CSV"
    mgr_run status --json
    jq -e '[.findings[] | select(.id == "migrate.status.grub_returned")][0].severity == "error"' <<< "$output"
}
