#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: the boot-time step. At the first boot after arming
# it checks five proofs that LamBoot booted this system. All hold: it removes the
# running distro's GRUB (ESP directory, firmware entries, packages) and nothing
# else, after archiving it. Any fails: it removes nothing, records which proof
# and why, and disarms. It never blocks boot (it returns 0 whatever happens) and
# a second run is a no-op.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; }

# Arm on the GRUB boot, then "reboot": the next boot went through LamBoot.
armed_and_rebooted() {
    grt_arm
    [ "$status" -eq 0 ]
    grt_boot_ok
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")
    : > "$STUB_LOG"
}

step() { grt_call grub_removal_boot_step; }

nothing_changed() {
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    [ "$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")" == "$NV_BEFORE" ]
    [ "$(grt_mutations)" == 0 ]
    grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
}

disarmed_with() {
    local proof="$1" text="$2"
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    [ ! -e "$STUB_STATE/enabled/lamboot-migrate-remove-grub.service" ]
    a=$(grt_attempt_file)
    grt_json_ok "$a"
    [ "$(jq -r .outcome "$a")" == proof_failed ]
    [ "$(jq -r .failed_proof "$a")" == "$proof" ]
    [[ "$(jq -r .reason "$a")" == *"$text"* ]]
    [ "$(jq -r ".proofs.$proof.result" "$a")" == no ]
}

@test "a step with nothing armed does nothing and returns 0" {
    mkdir -p "$LAMBOOT_GRUB_STATE_DIR"
    step
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"isn't armed"* ]]
    [ -z "$(ls -A "$LAMBOOT_GRUB_STATE_DIR")" ]
    [ "$(grt_mutations)" == 0 ]
}

@test "the step run as a plain user returns 0 and removes nothing" {
    armed_and_rebooted
    run --separate-stderr env -u LAMBOOT_GRUB_FAKE_ROOT bash "$GRT_HARNESS/call.sh" grub_removal_boot_step < /dev/null
    [ "$status" -eq 0 ]
    nothing_changed
    [ -e "$(grt_armed_file)" ]
}

@test "in the boot that armed it the step judges nothing and stays armed" {
    grt_arm; [ "$status" -eq 0 ]
    ESP_BEFORE=$(grt_tree_sums "$ESP"); : > "$STUB_LOG"
    grt_loaderinfo "LamBoot 0.17.1"; grt_lamboot_var LamBootState 2; grt_lamboot_var LamBootCrashCount 0
    step
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"the boot that armed the removal"* ]]
    [ -e "$(grt_armed_file)" ]
    [ ! -e "$(grt_attempt_file)" ]
    [ "$(grt_mutations)" == 0 ]
}

# ── all five proofs hold ────────────────────────────────────────────────────

@test "all proofs holding removes exactly the running distro's GRUB: directory, entry, packages, nothing else" {
    grt_require_jq
    armed_and_rebooted
    step
    [ "$status" -eq 0 ]
    # The ESP lost EFI/debian and nothing else.
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ -f "$ESP/EFI/LamBoot/BOOTX64.CSV" ]
    [ "$(grt_tree_sums "$ESP" | grep -v ' \./EFI/LamBoot/BOOTX64\.CSV$')" == "$(printf '%s\n' "$ESP_BEFORE" | grep -vE ' \./EFI/debian/(grubx64\.efi|grub\.cfg|BOOTX64\.CSV)$')" ]
    # Firmware: Boot0003 went; Windows, Fedora and LamBoot stayed, and so did the order of the rest.
    ! grt_nvram_has 0003
    grt_nvram_has 0001; grt_nvram_has 0004; grt_nvram_has 0005
    [ "$(cat "$STUB_NVRAM/order")" == "0005,0004,0001" ]
    # Packages: the two GRUB packages went; shim and the rest stayed.
    ! grep -q '^grub-efi-amd64 ' "$STUB_PKGS"; ! grep -q '^grub-efi-amd64-signed ' "$STUB_PKGS"
    grep -q '^shim-signed ' "$STUB_PKGS"; grep -q '^grub-efi-amd64-bin ' "$STUB_PKGS"; grep -q '^grub-common ' "$STUB_PKGS"
    grep -q '^efibootmgr ' "$STUB_PKGS"; grep -q '^mokutil ' "$STUB_PKGS"
    # The stub log holds exactly the three changes, in the order of the design: entries, then packages.
    [ "$(grep '^MUTATE ' "$STUB_LOG")" == "$(printf '%s\n' 'MUTATE apt-get purge -y -o DPkg::Lock::Timeout=300 grub-efi-amd64 grub-efi-amd64-signed' 'MUTATE efibootmgr -q -B -b 0003')" ]
    # Spent: no armed state, no unit.
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    grep -q '^systemctl disable lamboot-migrate-remove-grub.service' "$STUB_LOG"
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == removed ]
}

@test "REMOVAL.json validates and records everything done, the archive and what was left" {
    grt_require_jq
    armed_and_rebooted
    step
    f=$(grt_removal_file)
    [ -n "$f" ]
    grt_json_ok "$f"
    [ "$(jq -r .result "$f")" == removed ]
    [ "$(jq -r .mode "$f")" == armed_boot ]
    [ "$(jq -r .esp_dir "$f")" == EFI/debian ]
    [ "$(jq -r .removed_esp_dir "$f")" == '' ]
    [ "$(jq -r '.removed_esp_files | sort | join(" ")' "$f")" == "EFI/debian/BOOTX64.CSV EFI/debian/grub.cfg EFI/debian/grubx64.efi" ]
    [ "$(jq -r '[.removed_nvram_entries[].number] | join(",")' "$f")" == 0003 ]
    [ "$(jq -r '[.removed_packages[].name] | sort | join(" ")' "$f")" == "grub-efi-amd64 grub-efi-amd64-signed" ]
    [ "$(jq -r '[.proofs[] | .result] | join(" ")' "$f")" == "yes yes yes yes yes" ]
    [ "$(jq -r '[.steps[] | select(.ok == false)] | length' "$f")" == 0 ]
    [ "$(jq -r '[.left[] | .item] | sort | join("|")' "$f" | tr -d '\n')" == "Boot0004 Fedora|EFI/BOOT/BOOTX64.EFI|EFI/debian/mmx64.efi|EFI/debian/shimx64.efi|EFI/fedora" ]
    [[ "$(jq -r .kept_packages "$f")" == *shim-signed* ]]
    [ "$(jq -r .archive "$f")" == "$(dirname "$f")" ]
}

@test "the archive taken before the first deletion verifies and holds the directory byte for byte" {
    armed_and_rebooted
    step
    arch=$(dirname "$(grt_removal_file)")
    run bash -c "source '$LAMBOOT_LIB_DIR/lamboot-toolkit-lib.sh'; source '$LAMBOOT_LIB_DIR/lamboot-esp-snapshot.sh'; esp_snapshot_verify '$arch/esp'"
    [ "$status" -eq 0 ]
    grep -q 'EFI/debian/shimx64.efi' "$arch/esp/esp-manifest.tsv"
    ! grep -q 'EFI/fedora' "$arch/esp/esp-manifest.tsv"
    grep -q 'Boot0003\* debian' "$arch/nvram.before.txt"
    grep -q 'grub-efi-amd64-signed' "$arch/packages.txt"
    ( cd "$arch" && sha256sum -c --quiet ARCHIVE.SHA256SUMS )
}

@test "the firmware fallback is never removed, and a copy of the distro's loader there is listed" {
    armed_and_rebooted
    step
    [ -f "$ESP/EFI/BOOT/BOOTX64.EFI" ]
    grep -q 'EFI/BOOT/BOOTX64.EFI' "$(grt_removal_file)"
}

@test "status after a removal names the record and how to put it back" {
    armed_and_rebooted
    step
    grt_call grub_removal_status
    [[ "$output" == *"removed at 20"* ]]
    [[ "$output" == *"EFI/debian"* ]]
    [[ "$output" == *"remove-grub rollback"* ]]
}

# ── each proof failing alone ────────────────────────────────────────────────

@test "P1 alone failing (LoaderInfo not set) leaves everything in place and records P1" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$LAMBOOT_EFIVARS_DIR"/LoaderInfo-*
    step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P1 "did not go through LamBoot"
    [[ "$stderr" == *"proof P1 failed"* ]]
    [ "$(jq -r '[.proofs[] | select(.result == "no")] | length' "$(grt_attempt_file)")" == 1 ]
}

@test "P1 failing because LoaderInfo names another loader" {
    grt_require_jq
    armed_and_rebooted
    grt_loaderinfo "GRUB 2.12"
    step
    nothing_changed
    disarmed_with P1 "another loader"
}

@test "a LoaderInfo left by an earlier boot does not pass P1" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$LAMBOOT_EFIVARS_DIR"/LoaderImageIdentifier-*
    step
    nothing_changed
    disarmed_with P1 "LoaderImageIdentifier"
}

@test "a non-volatile LoaderImageIdentifier does not pass P1 either" {
    grt_require_jq
    armed_and_rebooted
    grt_bli LoaderImageIdentifier 07 '\EFI\LamBoot\lambootx64.efi'
    step
    nothing_changed
    disarmed_with P1 "LoaderImageIdentifier"
}

@test "P1 fails when this boot's loader image is another loader's" {
    grt_require_jq
    armed_and_rebooted
    grt_loaderimage '\EFI\systemd\systemd-bootx64.efi'
    step
    nothing_changed
    disarmed_with P1 "started from"
}

@test "P2 alone failing (BootCurrent is the distro's entry) leaves everything in place and records P2" {
    grt_require_jq
    armed_and_rebooted
    printf '0003\n' > "$STUB_NVRAM/current"
    step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P2 "not LamBoot"
    [ "$(jq -r '[.proofs[] | select(.result == "no")] | length' "$(grt_attempt_file)")" == 1 ]
}

@test "P2 failing because BootCurrent is missing" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$STUB_NVRAM/current"
    step
    nothing_changed
    disarmed_with P2 "BootCurrent is missing"
}

@test "P2 passes when the firmware fallback path started the boot and its bytes are LamBoot's" {
    armed_and_rebooted
    cp "$ESP/EFI/LamBoot/shimx64.efi" "$ESP/EFI/BOOT/BOOTX64.EFI"
    printf 'Boot0006* UEFI OS\tHD(1,GPT,%s,0x800,0x1e8000)/\\EFI\\BOOT\\BOOTX64.EFI\n' "$GRT_GUID" > "$STUB_NVRAM/entries/0006"
    printf '0006\n' > "$STUB_NVRAM/current"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
}

@test "P2 fails when the fallback path started the boot and its bytes are the distro's" {
    grt_require_jq
    armed_and_rebooted
    printf 'Boot0006* UEFI OS\tHD(1,GPT,%s,0x800,0x1e8000)/\\EFI\\BOOT\\BOOTX64.EFI\n' "$GRT_GUID" > "$STUB_NVRAM/entries/0006"
    printf '0006\n' > "$STUB_NVRAM/current"
    NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")
    step
    nothing_changed
    disarmed_with P2 "not LamBoot's"
}

@test "P3 alone failing (state is Booting) leaves everything in place and records P3" {
    grt_require_jq
    armed_and_rebooted
    grt_lamboot_var LamBootState 1
    step
    nothing_changed
    disarmed_with P3 "Booting"
    [ "$(jq -r '[.proofs[] | select(.result == "no")] | length' "$(grt_attempt_file)")" == 1 ]
}

@test "P3 failing because the crash counter isn't 0" {
    grt_require_jq
    armed_and_rebooted
    grt_lamboot_var LamBootCrashCount 2
    step
    nothing_changed
    disarmed_with P3 "crash count is 2"
}

@test "P3 failing because the variable can't be read" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$LAMBOOT_EFIVARS_DIR"/LamBootState-*
    step
    nothing_changed
    disarmed_with P3 "can't be read"
}

@test "P4 alone failing (inspect finds no trust log, exit 3) leaves everything in place and records P4" {
    grt_require_jq
    armed_and_rebooted
    STUB_INSPECT_RC=3 step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P4 "no trust log"
    [ "$(jq -r '[.proofs[] | select(.result == "no")] | length' "$(grt_attempt_file)")" == 1 ]
}

@test "P4 failing on an integrity violation (exit 4)" {
    grt_require_jq
    armed_and_rebooted
    STUB_INSPECT_RC=4 step
    nothing_changed
    disarmed_with P4 "exited 4"
}

@test "P4 failing when the trust log names no kernel start" {
    grt_require_jq
    armed_and_rebooted
    STUB_INSPECT_LINE='lamboot-inspect: verdict=ok events=3 verified_via=- kernel_sha256=- boot=0123456789ab' step
    nothing_changed
    disarmed_with P4 "no kernel start"
}

@test "P4 passes at diagnose --strict --quiet and the stub saw those words" {
    armed_and_rebooted
    step
    grep -q "^lamboot-inspect diagnose --strict --quiet --esp $ESP" "$STUB_LOG"
}

@test "P5 alone failing (the LamBoot binary changed under the recorded hash) leaves everything in place and records P5" {
    grt_require_jq
    armed_and_rebooted
    printf 'tampered\n' >> "$ESP/EFI/LamBoot/lambootx64.efi"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    step
    nothing_changed
    disarmed_with P5 "hash neither"
    [ "$(jq -r '[.proofs[] | select(.result == "no")] | length' "$(grt_attempt_file)")" == 1 ]
}

@test "P5 failing because the LamBoot binary is gone" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$ESP/EFI/LamBoot/lambootx64.efi"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    step
    nothing_changed
    disarmed_with P5 "is not on the ESP"
}

@test "P5 failing because another entry is first in BootOrder" {
    grt_require_jq
    armed_and_rebooted
    printf '0003,0005,0004,0001\n' > "$STUB_NVRAM/order"
    NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")
    step
    nothing_changed
    disarmed_with P5 "not LamBoot's"
}

@test "P5 failing because the fallback LamBoot owns no longer matches the manifest" {
    grt_require_jq
    printf 'fallback\n' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    printf 'sha256:%s  EFI/BOOT/BOOTX64.EFI\n' "$(sha256sum "$ESP/EFI/BOOT/BOOTX64.EFI" | cut -d' ' -f1)" >> "$ESP/EFI/LamBoot/.install-manifest"
    armed_and_rebooted
    printf 'replaced by another loader\n' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    step
    nothing_changed
    disarmed_with P5 "fallback"
}

@test "a LamBoot update since arming (binary and manifest both changed) is not a failed proof" {
    armed_and_rebooted
    printf 'LamBoot 0.17.2\n' > "$ESP/EFI/LamBoot/lambootx64.efi"
    grt_write_manifest
    step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
}

@test "unreadable efivars fail closed: the first failing proof is recorded and nothing is removed" {
    grt_require_jq
    armed_and_rebooted
    rm -rf "$LAMBOOT_EFIVARS_DIR"
    step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P1 "not set"
}

@test "on OpenRC the removal needs P1, P2, P4 and P5 only: LamBootState is not asked" {
    grt_require_jq
    rm -rf "$LAMBOOT_GRUB_ROOT/run/systemd"
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/runlevels/default"; : > "$LAMBOOT_GRUB_ROOT/etc/runlevels/default/local"
    armed_and_rebooted
    rm -f "$LAMBOOT_EFIVARS_DIR"/LamBootState-* "$LAMBOOT_EFIVARS_DIR"/LamBootCrashCount-*
    step
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ "$(jq -r .proofs.P3.result "$(grt_removal_file)")" == na ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/local.d/50-lamboot-remove-grub.start" ]
}

# ── narrowing: only what is attributable to the running distro's GRUB ───────

@test "on an ESP shared by two distros only the running distro's GRUB goes" {
    grt_require_jq
    grt_os fedora
    printf '%s\n' 'grub2-efi-x64 2.12-1.fc45' 'grub2-efi-x64-modules 2.12-1.fc45' 'grub2-common 2.12-1.fc45' 'shim-x64 15.8-3' 'efibootmgr 18' > "$STUB_PKGS"
    armed_and_rebooted
    step
    [ ! -e "$ESP/EFI/fedora/grubx64.efi" ]
    [ -f "$ESP/EFI/fedora/shimx64.efi" ]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
    [ "$(grt_tree_sums "$ESP" | grep -v ' \./EFI/LamBoot/BOOTX64\.CSV$')" == "$(printf '%s\n' "$ESP_BEFORE" | grep -vE ' \./EFI/fedora/(grubx64\.efi|grub\.cfg)$')" ]
    ! grt_nvram_has 0004
    grt_nvram_has 0003; grt_nvram_has 0005; grt_nvram_has 0001
    grep -q '^shim-x64 ' "$STUB_PKGS"; grep -q '^grub2-common ' "$STUB_PKGS"
    ! grep -q '^grub2-efi-x64 ' "$STUB_PKGS"
    [ "$(grep '^MUTATE efibootmgr' "$STUB_LOG" | head -n1)" == 'MUTATE efibootmgr -q -B -b 0004' ]
    grep -q '^MUTATE dnf -y .* remove grub2-efi-x64 grub2-efi-x64-modules$' "$STUB_LOG"
    [ "$(jq -r '[.left[] | .item] | index("EFI/debian") != null' "$(grt_removal_file)")" == true ]
}

@test "an entry labeled LamBoot whose path is inside the GRUB directory is kept" {
    grt_nvram_add 0007 "LamBoot (old)" '\EFI\debian\lambootx64.efi'
    armed_and_rebooted
    step
    grt_nvram_has 0007
    ! grt_nvram_has 0003
}

@test "an entry labeled like the distro but pointing into LamBoot's directory is kept" {
    grt_nvram_add 0007 debian '\EFI\LamBoot\lambootx64.efi'
    armed_and_rebooted
    step
    grt_nvram_has 0007
    ! grt_nvram_has 0003
}

@test "an entry on another disk's ESP with the same loader path is kept" {
    grt_nvram_add 0007 debian '\EFI\debian\shimx64.efi' aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee
    armed_and_rebooted
    step
    grt_nvram_has 0007
    ! grt_nvram_has 0003
}

@test "an entry whose label says debian but whose loader is another distro's is kept" {
    grt_nvram_add 0007 "debian backup" '\EFI\fedora\shimx64.efi'
    armed_and_rebooted
    step
    grt_nvram_has 0007; grt_nvram_has 0004
}

@test "an entry that appeared in the GRUB directory after arming is left and listed" {
    grt_require_jq
    grt_arm; [ "$status" -eq 0 ]
    grt_nvram_add 0008 "debian new" '\EFI\debian\grubx64.efi'
    grt_boot_ok
    step
    grt_nvram_has 0008
    ! grt_nvram_has 0003
    [ "$(jq -r '[.left[] | select(.reason | contains("appeared after"))] | length' "$(grt_removal_file)")" == 1 ]
}

@test "a GRUB package installed after arming is left and listed" {
    grt_require_jq
    grt_arm; [ "$status" -eq 0 ]
    printf 'grub-efi-arm64 2.12\n' >> "$STUB_PKGS"
    grt_boot_ok
    step
    grep -q '^grub-efi-arm64 ' "$STUB_PKGS"
    ! grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
}

# ── refusals that happen before the first deletion ──────────────────────────

@test "a purge that now drags a meta-package out refuses the whole removal with GRUB intact" {
    grt_require_jq
    armed_and_rebooted
    printf 'shim-signed\n' > "$T/collateral"
    STUB_COLLATERAL="$T/collateral" step
    [ "$status" -eq 0 ]
    nothing_changed
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == refused ]
    [[ "$(jq -r .reason "$(grt_attempt_file)")" == *"would also remove: shim-signed"* ]]
    [ ! -e "$(grt_armed_file)" ]
}

@test "a different distro's GRUB directory at the boot than at arming refuses the removal" {
    grt_require_jq
    armed_and_rebooted
    grt_os ubuntu
    mkdir -p "$ESP/EFI/ubuntu"; echo g > "$ESP/EFI/ubuntu/grubx64.efi"
    ESP_BEFORE=$(grt_tree_sums "$ESP")
    step
    [ "$status" -eq 0 ]
    [ "$(grt_mutations)" == 0 ]
    [ -d "$ESP/EFI/debian" ]
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == refused ]
    [[ "$(jq -r .reason "$(grt_attempt_file)")" == *"EFI/ubuntu now"* ]]
    [ ! -e "$(grt_armed_file)" ]
}

@test "a proof that stops holding between the archive and the first deletion removes nothing" {
    grt_require_jq
    armed_and_rebooted
    printf '#!/bin/bash\nprintf "\\x07\\x00\\x00\\x00\\x01" > "%s/LamBootState-4c414d42-4f4f-5400-0000-000000000001"\n' "$LAMBOOT_EFIVARS_DIR" > "$T/hook.sh"
    chmod +x "$T/hook.sh"
    LAMBOOT_GRUB_TEST_HOOK="$T/hook.sh" step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P3 "changed before the first deletion"
}

@test "an archive that can't be written removes nothing" {
    [ "$EUID" -ne 0 ] || skip "root ignores directory modes"
    grt_require_jq
    armed_and_rebooted
    bdir=$(jq -r .backup_dir "$(grt_armed_file)")
    chmod 0500 "$bdir"
    step
    chmod 0700 "$bdir"
    [ "$status" -eq 0 ]
    nothing_changed
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == refused ]
}

# ── never blocking boot: a hung helper is cut by a timeout ──────────────────

@test "a hung efibootmgr is cut by the timeout and nothing is removed" {
    grt_require_jq
    armed_and_rebooted
    STUB_HANG=list LAMBOOT_GRUB_TIMEOUT=2 step
    [ "$status" -eq 0 ]
    nothing_changed
    disarmed_with P2 "did not answer within 2 seconds"
}

@test "a hung package simulation is cut by the timeout and nothing is removed" {
    grt_require_jq
    armed_and_rebooted
    STUB_HANG=apt-sim LAMBOOT_GRUB_TIMEOUT=2 step
    [ "$status" -eq 0 ]
    nothing_changed
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == refused ]
    [[ "$(jq -r .reason "$(grt_attempt_file)")" == *"simulation failed"* ]]
}

@test "a hung lamboot-inspect is cut by the timeout and fails P4" {
    grt_require_jq
    armed_and_rebooted
    STUB_HANG=inspect LAMBOOT_GRUB_TIMEOUT=2 step
    nothing_changed
    disarmed_with P4 "did not answer within 2 seconds"
}

# ── failures partway, and running twice ─────────────────────────────────────

@test "a firmware entry that won't delete is recorded and the rest still happens: result partial" {
    grt_require_jq
    armed_and_rebooted
    STUB_FAIL=delete step
    [ "$status" -eq 0 ]
    f=$(grt_removal_file)
    grt_json_ok "$f"
    [ "$(jq -r .result "$f")" == partial ]
    [ "$(jq -r '[.steps[] | select(.ok == false)] | .[0].target' "$f")" == Boot0003 ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    grt_nvram_has 0003
    [ "$(jq -r .outcome "$(grt_attempt_file)")" == partial ]
    [ ! -e "$(grt_armed_file)" ]
}

@test "a package purge that fails whole is recorded as failed, with the ESP and the entry still there" {
    grt_require_jq
    armed_and_rebooted
    STUB_FAIL=purge step
    f=$(grt_removal_file)
    [ "$(jq -r .result "$f")" == failed ]
    [ "$(jq -r '[.steps[] | select(.ok == false)] | .[0].step' "$f")" == package_purge ]
    [ -e "$ESP/EFI/debian/grubx64.efi" ]; grt_nvram_has 0003
    grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
}

@test "a second run of the step after a removal is a no-op" {
    armed_and_rebooted
    step; [ "$status" -eq 0 ]
    state_sum=$(cd "$LAMBOOT_GRUB_STATE_DIR" && sha256sum * | sort)
    esp_sum=$(grt_tree_sums "$ESP"); log_sum=$(sha256sum "$STUB_LOG")
    step
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"isn't armed"* ]]
    [ "$(cd "$LAMBOOT_GRUB_STATE_DIR" && sha256sum * | sort)" == "$state_sum" ]
    [ "$(grt_tree_sums "$ESP")" == "$esp_sum" ]
    [ "$(sha256sum "$STUB_LOG")" == "$log_sum" ]
}

@test "a second run after a failed proof is a no-op and keeps the record of the first" {
    grt_require_jq
    armed_and_rebooted
    rm -f "$LAMBOOT_EFIVARS_DIR"/LoaderInfo-*
    step
    sum=$(sha256sum "$(grt_attempt_file)")
    grt_boot_ok
    step
    [ "$status" -eq 0 ]
    [ "$(sha256sum "$(grt_attempt_file)")" == "$sum" ]
    [ -d "$ESP/EFI/debian" ]
}

@test "an interrupted removal is never retried" {
    armed_and_rebooted
    cp "$(grt_armed_file)" "$LAMBOOT_GRUB_STATE_DIR/remove-grub.executing.json"
    step
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"didn't finish; not retrying"* ]]
    nothing_changed
    grt_call grub_removal_status
    [[ "$output" == *"interrupted"* ]]
}

@test "after a failed proof status names the proof, and the packages, directory and entries are untouched" {
    armed_and_rebooted
    printf '0003\n' > "$STUB_NVRAM/current"
    step
    grt_call grub_removal_status
    [[ "$output" == *"disarmed (proof failed)"* ]]
    [[ "$output" == *"Failed proof: P2"* ]]
    [[ "$output" == *"untouched"* ]]
    grt_call grub_removal_status_json
    [ "$(printf '%s' "$output" | jq -r .state)" == disarmed ]
    [ "$(printf '%s' "$output" | jq -r .failed_proof)" == P2 ]
}
