#!/usr/bin/env bats
# The facts about the machine around the boot: the TPM, the firmware of a VM and
# the tools the scan shells out to. Hardware is a fixture tree of what /sys
# shows; nothing here reads the machine the tests run on.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    dc_isolate
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

# with_sysfs: point the scan's /sys/class and /sys/devices reads at a tree of ours.
with_sysfs() {
    SYS="$BATS_TEST_TMPDIR/sysclass"
    mkdir -p "$SYS"
    printf '_sys_class_dir() { printf %%s %q; }\n' "$SYS" >> "$DC_OVERRIDES"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
}

tpm() {
    mkdir -p "$SYS/tpm/tpm0"
    printf '%s\n' "$1" > "$SYS/tpm/tpm0/tpm_version_major"
    shift
    local bank
    for bank in "$@"; do mkdir -p "$SYS/tpm/tpm0/pcr-$bank"; done
}

@test "a TPM 2.0 with a SHA-256 bank passes and the banks are listed" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    tpm 2 sha1 sha256
    dc_run --category tpm
    [ "$(f tpm.present '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f tpm.present '.context.banks | join(",")')" = "sha1,sha256" ]
    [ "$(f tpm.present '.context.version')" = "2.0" ]
}

@test "a TPM with no SHA-256 bank, and a TPM 1.2, are warnings" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    tpm 2 sha1
    dc_run --category tpm
    [ "$(f tpm.present '"\(.severity) \(.status)"')" = "warning warn" ]
    rm -rf "$SYS/tpm"; tpm 1 sha1
    dc_run --category tpm
    [ "$(f tpm.present '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f tpm.present '.message')" == *"1.2"* ]]
}

@test "no TPM is information, not a failure" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    dc_run --category tpm
    [ "$(f tpm.present '"\(.severity) \(.status)"')" = "info skip" ]
    [ "$status" -eq 0 ]
}

@test "a TPM whose banks the kernel doesn't list is still reported" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    tpm 2
    dc_run --category tpm
    [ "$(f tpm.present '.status')" = "pass" ]
    [ "$(f tpm.present '.context.banks | length')" = "0" ]
}

dmi() {
    mkdir -p "$SYS/dmi/id"
    printf '%s\n' "$1" > "$SYS/dmi/id/bios_vendor"
    printf '%s\n' "$2" > "$SYS/dmi/id/bios_version"
    printf '%s\n' "$3" > "$SYS/dmi/id/product_name"
}

@test "a VM running OVMF reports the firmware version and the machine type" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    dmi "EDK II" "edk2-stable202308" "Standard PC (Q35 + ICH9, 2009)"
    dc_run --category vm
    [ "$(f vm.ovmf_version '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f vm.ovmf_version '.context.version')" = "edk2-stable202308" ]
    [ "$(f vm.boot_mode '.context.machine')" = "q35" ]
    [ "$(f vm.boot_mode '.context.mode')" = "uefi" ]
}

@test "Proxmox's build of OVMF, whose vendor string is 'Proxmox distribution of EDK II', is OVMF" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    dmi "Proxmox distribution of EDK II" "4.2026.08-1" "Standard PC (Q35 + ICH9, 2009)"
    dc_run --category vm
    [ "$(f vm.ovmf_version '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f vm.ovmf_version '.context.version')" = "4.2026.08-1" ]
}

@test "a VM on another firmware, or a real machine, has no OVMF finding" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    dmi "American Megatrends" "1.2.3" "Some Board"
    dc_run --category vm
    [ "$(f vm.ovmf_version '.status')" = "skip" ]
    dc_stub systemd-detect-virt "echo none"
    dc_run --category vm
    [ -z "$(f vm.ovmf_version '.id')" ]
}

@test "a VM whose firmware strings can't be read says so" {
    dc_prepare diagnose-fedora-201
    with_sysfs
    dc_run --category vm
    [ "$(f vm.ovmf_version '.status')" = "skip" ]
}

@test "each tool the scan shells out to has a finding, a pass when installed" {
    dc_prepare diagnose-fedora-201
    dc_stub python3 "exec $(command -v python3) \"\$@\""
    dc_run --category prereq
    [ "$(f prereq.efibootmgr '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f prereq.mokutil '.status')" = "pass" ]
    [ "$(f prereq.sbverify '.status')" = "pass" ]
    [ "$(f prereq.python3 '.status')" = "pass" ]
    [ "$(f prereq.fsck_fat '.status')" = "pass" ]
}

@test "a missing tool is a warning skip that names the package, and the others stay passes" {
    dc_prepare diagnose-fedora-201
    printf 'command() { if [[ "$1" == -v && ( "$2" == mokutil || "$2" == sbverify ) ]]; then return 1; fi; builtin command "$@"; }\n' >> "$DC_OVERRIDES"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    dc_run --category prereq
    [ "$(f prereq.mokutil '"\(.severity) \(.status)"')" = "warning skip" ]
    [[ "$(f prereq.mokutil '.remediation.summary')" == *"mokutil"* ]]
    [ "$(f prereq.sbverify '.status')" = "skip" ]
    [ "$(f prereq.efibootmgr '.status')" = "pass" ]
    [ "$status" -eq 0 ]
}

@test "a category named on the command line that can't run for want of its tool is exit 7, as before" {
    dc_prepare diagnose-fedora-201
    printf 'command() { if [[ "$1" == -v && "$2" == efibootmgr ]]; then return 1; fi; builtin command "$@"; }\n' >> "$DC_OVERRIDES"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    dc_run boot_entries
    [ "$status" -eq 7 ]
}

@test "tpm and prereq are categories diagnose lists" {
    run env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-diagnose" bogus
    [ "$status" -eq 1 ]
    [[ "$stderr$output" == *"tpm"* && "$stderr$output" == *"prereq"* ]]
}
