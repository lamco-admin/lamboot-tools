#!/usr/bin/env bats
# lib/lamboot-grub-removal.sh: removal right now. It exists only behind a typed
# word: remove-grub when all five proofs hold on this boot, and
# remove-grub-without-boot-test when they don't. No flag, environment variable or
# answer file stands in for the word. The same archive is taken first.

load fixtures/small/grub-removal-harness/helpers

setup() { grt_setup; ESP_BEFORE=$(grt_tree_sums "$ESP"); NV_BEFORE=$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order"); }

untouched() {
    [ "$(grt_tree_sums "$ESP")" == "$ESP_BEFORE" ]
    [ "$(cat "$STUB_NVRAM"/entries/* "$STUB_NVRAM/order")" == "$NV_BEFORE" ]
    [ "$(grt_mutations)" == 0 ]
    grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
}

now_typed() { grt_call_typed "$1" grub_removal_now "$ESP"; }

@test "with all proofs holding, the word remove-grub removes the running distro's GRUB" {
    grt_require_jq
    grt_boot_ok
    now_typed remove-grub
    [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    [ -d "$ESP/EFI/fedora" ]
    ! grt_nvram_has 0003
    ! grep -q '^grub-efi-amd64 ' "$STUB_PKGS"; grep -q '^shim-signed ' "$STUB_PKGS"
    f=$(grt_removal_file)
    grt_json_ok "$f"
    [ "$(jq -r .mode "$f")" == immediate ]
    [ "$(jq -r .result "$f")" == removed ]
    [ "$(jq -r '[.proofs[] | .result] | join(" ")' "$f")" == "yes yes yes yes yes" ]
    [[ "$stderr" == *"type remove-grub to proceed"* ]]
}

@test "with a proof failing, the prompt says so in words and says rescue media is needed" {
    now_typed nonsense
    [ "$status" -eq 5 ]
    [[ "$stderr" == *"WITHOUT A BOOT TEST"* ]]
    [[ "$stderr" == *"proof P1 does not hold"* ]]
    [[ "$stderr" == *"rescue media"* ]]
    [[ "$stderr" == *"remove-grub-without-boot-test"* ]]
    untouched
}

@test "with a proof failing, the word remove-grub is not enough" {
    now_typed remove-grub
    [ "$status" -eq 5 ]
    [[ "$stderr" == *"the word is remove-grub-without-boot-test"* ]]
    untouched
}

@test "with a proof failing, remove-grub-without-boot-test removes, and the record says it had no boot test" {
    grt_require_jq
    now_typed remove-grub-without-boot-test
    [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
    f=$(grt_removal_file)
    [ "$(jq -r .mode "$f")" == immediate_without_boot_test ]
    [ "$(jq -r .proofs.P1.result "$f")" == no ]
    [ "$(jq -r .result "$f")" == removed ]
}

@test "with all proofs holding, the without-boot-test word is the wrong word" {
    grt_boot_ok
    now_typed remove-grub-without-boot-test
    [ "$status" -eq 5 ]
    untouched
}

@test "answers that are close to the word don't pass" {
    grt_boot_ok
    for text in yes y Y remove-grub-now REMOVE-GRUB 'remove-grub ' ' remove-grub' remove_grub ''; do
        now_typed "$text"
        [ "$status" -eq 5 ]
    done
    untouched
}

@test "no toolkit flag answers the prompt: --yes, --auto and --force are ignored" {
    grt_boot_ok
    GRT_FLAGS="LAMBOOT_YES=1 LAMBOOT_AUTO=1 LAMBOOT_FORCE=1" grt_call grub_removal_now "$ESP"
    [ "$status" -eq 5 ]
    untouched
    GRT_FLAGS="LAMBOOT_YES=1 LAMBOOT_AUTO=1 LAMBOOT_FORCE=1" grt_call_typed 'yes' grub_removal_now "$ESP"
    [ "$status" -eq 5 ]
    untouched
}

@test "no environment variable answers the prompt either" {
    grt_boot_ok
    LAMBOOT_YES=1 LAMBOOT_AUTO=1 LAMBOOT_FORCE=1 LAMBOOT_CONFIRM=remove-grub LAMBOOT_ANSWER=remove-grub GRUB_REMOVAL_CONFIRM=remove-grub \
        LAMBOOT_GRUB_CONFIRM=remove-grub LAMBOOT_ASSUME_YES=1 YES=1 CONFIRM=remove-grub grt_call grub_removal_now "$ESP"
    [ "$status" -eq 5 ]
    untouched
}

@test "a closed stdin is a refusal, not an answer" {
    grt_boot_ok
    grt_call grub_removal_now "$ESP"
    [ "$status" -eq 5 ]
    untouched
}

@test "--dry-run asks nothing, prints the plan and removes nothing" {
    grt_boot_ok
    GRT_FLAGS="LAMBOOT_DRY_RUN=1" grt_call grub_removal_now "$ESP"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"dry run: REMOVE"* ]]
    untouched
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "the archive is complete and verified before the first deletion" {
    grt_boot_ok
    printf '#!/bin/bash\nmut=$(grep -c "^MUTATE " "%s")\narch=$(find "%s" -name ARCHIVE.SHA256SUMS -printf "%%h")\nprintf "%%s %%s\\n" "$mut" "$(ls "$arch/esp" | tr "\\n" ",")" > "%s"\n' \
        "$STUB_LOG" "$LAMBOOT_BACKUP_ROOT" "$T/hook.out" > "$T/hook.sh"
    chmod +x "$T/hook.sh"
    LAMBOOT_GRUB_TEST_HOOK="$T/hook.sh" now_typed remove-grub
    [ "$status" -eq 0 ]
    read -r mut files < "$T/hook.out"
    [ "$mut" == 0 ]
    [[ "$files" == *esp-manifest.tsv* && "$files" == *esp-tree.tar.gz* && "$files" == *SHA256SUMS* ]]
}

@test "removal right now consumes an armed removal: the one-shot and the state go" {
    grt_arm; [ "$status" -eq 0 ]
    grt_boot_ok
    now_typed remove-grub
    [ "$status" -eq 0 ]
    [ ! -e "$(grt_armed_file)" ]
    [ ! -e "$LAMBOOT_GRUB_ROOT/etc/systemd/system/lamboot-migrate-remove-grub.service" ]
    [ ! -e "$ESP/EFI/debian/grubx64.efi" ]
}

@test "a proxmox-boot-tool host is refused before anything is asked" {
    mkdir -p "$LAMBOOT_GRUB_ROOT/etc/kernel"; : > "$LAMBOOT_GRUB_ROOT/etc/kernel/proxmox-boot-uuids"
    grt_boot_ok
    now_typed remove-grub
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"proxmox-boot-tool"* ]]
    [[ "$stderr" != *"to proceed"* ]]
    untouched
}

@test "a purge that would drag shim out asks to disable GRUB, and purges nothing" {
    grt_boot_ok
    printf 'shim-signed\n' > "$T/collateral"
    STUB_COLLATERAL="$T/collateral" now_typed remove-grub
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"DISABLE debian"* || "$stderr" == *"DISABLE Debian"* ]]
    [[ "$stderr" == *"would also remove: shim-signed"* ]]
    grep -q '^grub-efi-amd64 ' "$STUB_PKGS"
    ! grep -q '^MUTATE apt-get' "$STUB_LOG"
}

@test "a proof that stops holding after the word was typed removes nothing" {
    grt_boot_ok
    printf '#!/bin/bash\nprintf "\\x07\\x00\\x00\\x00\\x01" > "%s/LamBootState-4c414d42-4f4f-5400-0000-000000000001"\n' "$LAMBOOT_EFIVARS_DIR" > "$T/hook.sh"
    chmod +x "$T/hook.sh"
    LAMBOOT_GRUB_TEST_HOOK="$T/hook.sh" now_typed remove-grub
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"stopped holding"* ]]
    [ "$(grt_mutations)" == 0 ]
    [ -d "$ESP/EFI/debian" ]
}

@test "removal right now as a plain user is refused with 7" {
    grt_boot_ok
    run --separate-stderr env -u LAMBOOT_GRUB_FAKE_ROOT bash "$GRT_HARNESS/call.sh" grub_removal_now "$ESP" < /dev/null
    [ "$status" -eq 7 ]
    untouched
}

@test "boot_is_proven says yes only when the proofs hold" {
    grt_boot_ok
    grt_call grub_removal_boot_is_proven "$ESP"
    [ "$status" -eq 0 ]
    rm -f "$LAMBOOT_EFIVARS_DIR"/LoaderInfo-*
    grt_call grub_removal_boot_is_proven "$ESP"
    [ "$status" -eq 1 ]
    untouched
}
