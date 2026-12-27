#!/usr/bin/env bats
# The fallback loader \EFI\BOOT\BOOTX64.EFI (LABC-03, T1-11 b and c). On the lab
# guest, with Secure Boot on and shim as the original fallback, repair rebuilt it
# from lambootx64.efi: the firmware then started LamBoot without shim and the
# kernel was refused ("not in db, no shim"). The same code replaced the
# original through `mv -f` then `cp`, so a kill between them left no fallback,
# and a second run overwrote .pre-lamboot with the first run's replacement.

load fixtures/small/repair-harness/helpers
load support/noseek-efivars

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
}

is_lamboot() { grep -q 'LamBoot' "$1"; }

@test "Secure Boot on, fallback gone: it is rebuilt as the distribution's shim, never as LamBoot" {
    mv "$BOOT/BOOTX64.EFI" "$BOOT/BOOTX64.EFI.gone"
    rh_repair --auto
    [ "$status" -eq 0 ]
    cmp "$BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
    ! is_lamboot "$BOOT/BOOTX64.EFI"
}

@test "the files shim needs are put beside it: second stage, MokManager and the fallback loader" {
    mv "$BOOT/BOOTX64.EFI" "$BOOT/BOOTX64.EFI.gone"
    rm "$BOOT/grubx64.efi" "$BOOT/mmx64.efi" "$BOOT/fbx64.efi"
    rh_repair --auto
    [ "$status" -eq 0 ]
    cmp "$BOOT/grubx64.efi" "$RH_ESP/EFI/debian/grubx64.efi"
    cmp "$BOOT/mmx64.efi" "$RH_ESP/EFI/debian/mmx64.efi"
    cmp "$BOOT/fbx64.efi" "$RH_ESP/EFI/debian/fbx64.efi"
    [ ! -e "$BOOT/BOOTX64.CSV" ]
}

@test "the second stage is the name the shim binary carries (grub.efi for a SUSE-style shim)" {
    rh_fake_shim "$RH_ESP/EFI/debian/shimx64.efi" SUSE grub.efi
    rh_fake_grub "$RH_ESP/EFI/debian/grub.efi" SUSE
    rm -f "$BOOT/BOOTX64.EFI" "$BOOT/grubx64.efi" "$BOOT/mmx64.efi" "$BOOT/fbx64.efi"
    rh_repair --auto
    [ "$status" -eq 0 ]
    cmp "$BOOT/grub.efi" "$RH_ESP/EFI/debian/grub.efi"
    [ ! -e "$BOOT/grubx64.efi" ]
}

@test "a shim with no second stage beside it is refused: no fallback is written, and the run says why" {
    rm -f "$BOOT/BOOTX64.EFI" "$BOOT/grubx64.efi" "$RH_ESP/EFI/debian/grubx64.efi"
    rh_repair --auto
    [ "$status" -ne 0 ]
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    [[ "$output$stderr" == *"second stage"* ]]
}

@test "Secure Boot off but a shim on the ESP: still shim" {
    rh_secure_boot off
    mv "$BOOT/BOOTX64.EFI" "$BOOT/BOOTX64.EFI.gone"
    rh_repair --auto
    [ "$status" -eq 0 ]
    ! is_lamboot "$BOOT/BOOTX64.EFI"
    cmp "$BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
}

@test "Secure Boot off and no shim anywhere: LamBoot is an acceptable fallback" {
    rh_secure_boot off
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    rh_repair --auto
    [ "$status" -eq 0 ]
    is_lamboot "$BOOT/BOOTX64.EFI"
}

@test "Secure Boot state unreadable and no shim: the step is refused with a reason, nothing is written" {
    rh_secure_boot unset
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.fallback.cant_restore")] | length == 1' >/dev/null
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.action | test("fallback"))] | length == 0' >/dev/null
    [ ! -e "$BOOT/BOOTX64.EFI" ]
}

@test "Secure Boot on and no shim on the ESP: the step is refused with a reason" {
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    rh_repair --auto
    [[ "$output$stderr" == *"no shim"* || "$output$stderr" == *"no shimx64.efi"* ]]
    [ ! -e "$BOOT/BOOTX64.EFI" ]
}

@test "two distribution shims and none matching os-release: refused, not guessed" {
    mkdir -p "$RH_ESP/EFI/ubuntu"
    rh_fake_shim "$RH_ESP/EFI/ubuntu/shimx64.efi" UBUNTU
    printf 'ID=arch\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    rm "$BOOT/BOOTX64.EFI"
    rh_repair --auto
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    [[ "$output$stderr" == *"distribution shims"* ]]
}

@test "the lab's damage state, a bare LamBoot as the fallback under Secure Boot, is put right and the LamBoot copy kept" {
    cp "$RH_ESP/EFI/LamBoot/lambootx64.efi" "$BOOT/BOOTX64.EFI"
    rh_repair --auto
    [ "$status" -eq 0 ]
    cmp "$BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
    kept=$(ls "$BOOT"/BOOTX64.EFI.pre-repair-* | head -1)
    is_lamboot "$kept"
}

@test "a foreign fallback under Secure Boot is replaced by shim and kept beside it" {
    rh_fake_grub "$BOOT/BOOTX64.EFI" GRUBFB
    rh_repair --auto
    [ "$status" -eq 0 ]
    cmp "$BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
    grep -q 'GRUB-GRUBFB' "$(ls "$BOOT"/BOOTX64.EFI.pre-repair-* | head -1)"
}

@test "a fallback that is already shim with its files needs no step" {
    rh_repair --auto
    [ "$status" -eq 3 ]
}

@test ".pre-lamboot is never overwritten by a second run" {
    rh_secure_boot off
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi"
    rh_fake_grub "$BOOT/BOOTX64.EFI" ONE
    rh_repair --auto
    [ "$status" -eq 0 ]
    grep -q 'GRUB-ONE' "$BOOT/BOOTX64.EFI.pre-lamboot"
    rh_fake_grub "$BOOT/BOOTX64.EFI" TWO
    sleep 1
    rh_repair --auto
    [ "$status" -eq 0 ]
    grep -q 'GRUB-ONE' "$BOOT/BOOTX64.EFI.pre-lamboot"
    grep -q 'GRUB-TWO' "$(ls "$BOOT"/BOOTX64.EFI.pre-lamboot-* | head -1)"
}

@test "a failed rename leaves the old fallback in place and no temp file behind" {
    rh_fake_grub "$BOOT/BOOTX64.EFI" KEEP
    printf '#!/bin/bash\n[[ "${*: -1}" == */BOOTX64.EFI ]] && exit 1\nexec /usr/bin/mv "$@"\n' > "$BATS_TEST_TMPDIR/stubs/mv"
    chmod +x "$BATS_TEST_TMPDIR/stubs/mv"
    rh_repair --auto
    [ "$status" -ne 0 ]
    grep -q 'GRUB-KEEP' "$BOOT/BOOTX64.EFI"
    [ -z "$(ls "$BOOT" | grep 'lamboot-tmp' || true)" ]
}

@test "the backup holds the fallback loader as it was before the change" {
    rh_fake_grub "$BOOT/BOOTX64.EFI" BEFORE
    rh_repair --auto --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    grep -q 'GRUB-BEFORE' "$dir/files$BOOT/BOOTX64.EFI"
}

@test "a new NVRAM entry under Secure Boot points at shim, as lamboot-install makes it" {
    export STUB_EFIBOOTMGR=""
    rh_repair --auto
    [ "$status" -eq 0 ]
    [[ "$(rh_calls '^efibootmgr --create')" == *'\EFI\LamBoot\shimx64.efi'* ]]
}

@test "repair --dry-run leaves the fallback and everything else alone" {
    rh_fake_grub "$BOOT/BOOTX64.EFI" DRY
    before=$(rh_tree "$RH_ESP")
    rh_repair --dry-run
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

# LABR-02: stock Fedora ships no second stage beside the fallback shim; shim
# starts fbx64.efi instead.
@test "a stock Fedora ESP (shim fallback with fbx64.efi) is healthy: no finding and no step" {
    rh_esp_fedora
    before=$(rh_tree "$RH_ESP")
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id | startswith("repair.fallback."))] | length == 0' >/dev/null
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.action | test("fallback"))] | length == 0' >/dev/null
    rh_repair --auto
    [ "$(rh_tree "$RH_ESP")" = "$before" ]
}

@test "an openSUSE-style fallback.efi beside the fallback shim counts the same way" {
    rh_esp_fedora
    mv "$BOOT/fbx64.efi" "$BOOT/fallback.efi"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.fallback.shim_files")] | length == 0' >/dev/null
}

@test "a shim fallback with neither a second stage nor a fallback loader still fails" {
    rh_esp_fedora
    rm "$BOOT/fbx64.efi"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.fallback.shim_files")] | length == 1' >/dev/null
}

@test "a real GRUB that names shim and MokManager is GRUB, not shim" {
    printf 'GRUB version grub_main shim_lock mmx64.efi MokManager\n' > "$BOOT/BOOTX64.EFI"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "repair.fallback.foreign") | .context.kind == "grub"' >/dev/null
}

@test "Secure Boot off is read where the variable files can't seek" {
    rh_secure_boot off
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    lbt_noseek_efivars
    rh_repair --auto
    [ "$status" -eq 0 ]
    is_lamboot "$BOOT/BOOTX64.EFI"
}

@test "a run with only a warning it can't act on doesn't call the system healthy" {
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    rh_repair --category fallback --auto
    [ "$status" -eq 3 ]
    [[ "$output$stderr" == *"No repair step applies"* ]]
    [[ "$output$stderr" != *"appears healthy"* ]]
}
