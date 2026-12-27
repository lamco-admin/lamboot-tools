#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: a package the distribution protects (Debian forky
# marks grub-efi-amd64-signed "Protected: yes"), the order of the removal, and
# what the user sees when a package manager fails.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; ESP_BEFORE=$(grt_tree_sums "$ESP"); NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order"); }

PURGE='MUTATE apt-get purge -y -o DPkg::Lock::Timeout=300'
PAIR='grub-efi-amd64 grub-efi-amd64-signed'

protected() { export STUB_PROTECTED=grub-efi-amd64-signed; }

boot_after_arm() {
    grt_arm
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    grt_boot_ok
    grt_call grub_removal_boot_step
}

esp_and_nvram_untouched() {
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    [ "$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")" == "$NV_BEFORE" ]
}

# A command the engine runs after the archive, right before the first change.
hook_writes() {
    printf '#!/bin/sh\nprintf "%%s\\n" "%s" > "%s"\n' "$1" "$2" > "$T/bin/hook"; chmod +x "$T/bin/hook"
    export LAMBOOT_GRUB_TEST_HOOK="$T/bin/hook"
}

@test "a protected package is purged with --allow-remove-essential, after the plan showed only the named packages" {
    grt_require_jq; protected
    boot_after_arm
    [ "$(grep '^MUTATE apt-get' "$STUB_LOG")" == "$PURGE --allow-remove-essential $PAIR" ]
    grep -q "^SIM apt-get -s .*purge --allow-remove-essential $PAIR" "$STUB_LOG"
    [ "$(jq -r .result "$(grt_removal_file)")" == removed ]
}

@test "without a protected package the flag is not passed" {
    boot_after_arm
    [ "$(grep '^MUTATE apt-get' "$STUB_LOG")" == "$PURGE $PAIR" ]
}

# disabled_for TEXT: arming goes on as disabling, gives apt's reason, and
# purges nothing.
disabled_for() {
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"$1"* ]]
    [[ "$stderr" == *"be disabled"* ]]
    ! grep -q '^MUTATE apt-get' "$STUB_LOG"
}

@test "a protected package whose removal would take another one is left, and GRUB is disabled" {
    protected
    printf 'linux-image-amd64\n' > "$T/collateral"; export STUB_COLLATERAL="$T/collateral"
    grt_arm
    disabled_for "would also remove: linux-image-amd64"
}

@test "the preflight says the same" {
    protected
    printf 'linux-image-amd64\n' > "$T/collateral"; export STUB_COLLATERAL="$T/collateral"
    grt_call grub_removal_preflight "$ESP"
    disabled_for "would also remove: linux-image-amd64"
    [ "$(grt_mutations)" == 0 ]
}

@test "a plan that installs or configures a package purges nothing and names it" {
    export STUB_SIM_EXTRA='Inst grub-pc (2.14 Debian:testing [amd64])'
    grt_arm
    disabled_for "would also install or change: grub-pc"
}

@test "a dry run prints the command with the flag a protected package needs" {
    protected
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_arm
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would run: apt-get purge -y -o DPkg::Lock::Timeout=300 --allow-remove-essential $PAIR"* ]]
    [ "$(grt_mutations)" == 0 ]
}

@test "the packages go before the firmware entry and the ESP files" {
    boot_after_arm
    [ "$(grep -E '^MUTATE (apt-get|efibootmgr)' "$STUB_LOG" | head -n1 | cut -d' ' -f2)" == apt-get ]
}

@test "a purge that removes nothing leaves the ESP and the entry, and shows the package manager's lines" {
    grt_require_jq
    export STUB_FAIL=purge STUB_PURGE_OUT='E: Sub-process /usr/bin/dpkg returned an error code (1)'
    boot_after_arm
    esp_and_nvram_untouched
    [[ "$stderr" == *"E: Sub-process /usr/bin/dpkg returned an error code (1)"* ]]
    f=$(grt_removal_file)
    [ "$(jq -r .result "$f")" == failed ]
    [[ "$(jq -r '.steps[] | select(.ok == false) | .detail' "$f")" == *"returned an error code (1)"* ]]
    [[ "$(jq -r .reason "$(grt_attempt_file)")" == *"returned an error code (1)"* ]]
}

@test "a purge that stops halfway is partial: it says what went, keeps GRUB's files, and names the rollback" {
    grt_require_jq
    export STUB_FAIL=purge-half
    boot_after_arm
    esp_and_nvram_untouched
    f=$(grt_removal_file)
    [ "$(jq -r .result "$f")" == partial ]
    [ "$(jq -r '[.removed_packages[].name] | join(" ")' "$f")" == grub-efi-amd64 ]
    [[ "$stderr" == *"removed: grub-efi-amd64"* ]]
    [[ "$stderr" == *"still installed: grub-efi-amd64-signed"* ]]
    [[ "$stderr" == *"not touched: the GRUB files"* ]]
    [[ "$stderr" == *"remove-grub rollback"* ]]
}

@test "the plan is checked again right before the purge" {
    export STUB_COLLATERAL="$T/collateral"
    grt_arm
    [ "$status" -eq 0 ]
    grt_boot_ok
    hook_writes linux-image-amd64 "$T/collateral"
    grt_call grub_removal_boot_step
    [[ "$stderr" == *"would also remove: linux-image-amd64"* ]]
    [ "$(grep -c '^MUTATE apt-get' "$STUB_LOG")" == 0 ]
    esp_and_nvram_untouched
}

@test "a simulation that fails shows the package manager's lines" {
    export STUB_SIM_FAIL='E: Could not get lock /var/lib/dpkg/lock-frontend'
    grt_arm
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"E: Could not get lock /var/lib/dpkg/lock-frontend"* ]]
}

@test "a dnf removal that fails keeps dnf's lines and leaves the ESP alone" {
    grt_require_jq
    grt_os fedora
    rm -rf "$ESP/EFI/debian" "$ESP/EFI/fedora" "$STUB_NVRAM/entries/0003" "$STUB_NVRAM/entries/0004"
    printf '0005,0001\n' > "$STUB_NVRAM/order"
    grt_nvram_add 0009 fedora '\EFI\fedora\shimx64.efi'
    mkdir -p "$ESP/EFI/fedora"; printf 'grub' > "$ESP/EFI/fedora/grubx64.efi"; printf 'shim' > "$ESP/EFI/fedora/shimx64.efi"
    printf '%s\n' 'grub2-efi-x64 2.12-1' 'shim-x64 15.8-3' > "$STUB_PKGS"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    export STUB_FAIL=purge STUB_PURGE_OUT='Error: rpm transaction failed'
    boot_after_arm
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    [[ "$stderr" == *"Error: rpm transaction failed"* ]]
    [ "$(jq -r .result "$(grt_removal_file)")" == failed ]
}
