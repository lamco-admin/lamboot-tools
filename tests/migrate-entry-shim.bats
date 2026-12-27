#!/usr/bin/env bats
# LamBoot registers itself at its first start, around shim. What the conversion
# leaves in the firmware when LamBoot is installed behind shim.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

load support/dev-only
load fixtures/small/lamboot-install-stub
load fixtures/small/lamboot-nvram-stub

setup() {
    lg_setup
    export LAMBOOT_GRUB_STATE_DIR="$BATS_TEST_TMPDIR/state" LAMBOOT_GRUB_ROOT="$BATS_TEST_TMPDIR/sys"
    mkdir -p "$LAMBOOT_GRUB_ROOT/run/systemd/system" "$LAMBOOT_GRUB_ROOT/etc/systemd/system"
    DONE="$LAMBOOT_GRUB_STATE_DIR/boot-entry.result"
    DIST="$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot"
    migrate_fake_pe "$DIST/lambootx64.efi" unsigned
    lbi_stub_write "$BATS_TEST_TMPDIR/stubs/lamboot-install"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

with_shim() {
    migrate_fake_pe "$DIST/lambootx64-signed.efi" signed; lbi_sign "$DIST/lambootx64-signed.efi"
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/lib/shim/shimx64.efi.signed" shim
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/lib/shim/mmx64.efi.signed" mm
}

# converted: a conversion under BIOS, then the first UEFI boot by the fallback
# path, where LamBoot has registered itself before anything else runs.
converted() {
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    nvs_setup
    nvs_lamboot_starts
}

uefi() {
    export MIG_FIRMWARE=uefi STUB_MOUNTED="/boot/efi" STUB_ESP_SOURCE="${ROOTDISK}2" STUB_PARTUUID="$NVS_UUID"
    export STUB_PARTS="$ROOTDISK
${ROOTDISK}2 2" STUB_LSBLK_OUT="$ROOTDISK"
}
oneshot() { uefi; migrate_run boot-entry-armed; }

only_entry() {
    [ "$(nvs_entries | wc -l)" -eq 1 ] && [ "$(nvs_entries | awk '{print $2}')" = "$1" ] || { nvs_entries >&2; nvs_order >&2; return 1; }
}

@test "the one-shot replaces LamBoot's own direct entry with one through shim, first" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    only_entry "$NVS_DIRECT"
    nvs_add 0005 debian '\EFI\debian\shimx64.efi' bbbbbbbb-1111-2222-3333-444444444444
    nvs_add 0006 UiApp 'x'
    oneshot
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    only_entry "$NVS_SHIM"
    [[ "$(nvs_order)" == "$(nvs_entries | awk '{print $1}'),0005,0006" ]] || { nvs_order >&2; return 1; }
    ! grep -q -- '--bootnext' "$STUB_LOG"
    grep -qF "$NVS_UUID $NVS_SHIM" "$(lg_backup_dir)/boot-entry.made"
    grep -q '^outcome created$' "$DONE"
    for _ in 1 2 3; do nvs_lamboot_starts; done
    only_entry "$NVS_SHIM"
}

@test "an entry through shim that isn't first is put first, and nothing else moves" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    nvs_add 0005 debian '\EFI\debian\shimx64.efi' bbbbbbbb-1111-2222-3333-444444444444
    nvs_add 0006 LamBoot "$NVS_SHIM"
    oneshot
    only_entry "$NVS_SHIM"
    [ "$(nvs_order)" = 0006,0005 ] || { nvs_order >&2; return 1; }
}

@test "another disk's LamBoot entry is left where it is" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    nvs_add 0005 LamBoot "$NVS_DIRECT" bbbbbbbb-1111-2222-3333-444444444444
    oneshot
    [ -e "$NVS/Boot0005" ] || return 1
    [ "$(nvs_entries | wc -l)" -eq 2 ]
}

@test "a direct entry that was listed before the conversion stays" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    cat "$NVS/Boot0000" > "$(lg_backup_dir)/efi-vars.txt"
    oneshot
    [ -e "$NVS/Boot0000" ] || return 1
    [ "$(nvs_entries | head -1 | awk '{print $2}')" = "$NVS_SHIM" ]
}

@test "a firmware that refuses the new entry keeps the direct one, and it is said" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    export STUB_NVRAM_REFUSE=create
    oneshot
    [ "$status" -eq 0 ]
    only_entry "$NVS_DIRECT"
    grep -q '^outcome failed$' "$DONE"
    [[ "$output" == *"refused"* ]] || { echo "$output" >&2; return 1; }
}

@test "a firmware that refuses the deletion leaves the shim entry first, and it is said" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    export STUB_NVRAM_REFUSE=delete
    oneshot
    [ "$(nvs_entries | head -1 | awk '{print $2}')" = "$NVS_SHIM" ] || { nvs_entries >&2; return 1; }
    grep -q '^outcome failed$' "$DONE"
    [[ "$output" == *"refused"* ]]
}

@test "a firmware that refuses the new order keeps the direct entry" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    nvs_add 0006 LamBoot "$NVS_SHIM"
    export STUB_NVRAM_REFUSE=order
    oneshot
    [ -e "$NVS/Boot0000" ] || return 1
    grep -q '^outcome failed$' "$DONE"
}

@test "phase 9 run again from the UEFI boot replaces the direct entry too" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    uefi; export STUB_PTTYPE_vda=gpt
    migrate_run to-uefi --stage nvram --backup-dir "$(lg_backup_dir)" --yes
    only_entry "$NVS_SHIM" || { echo "$output" >&2; return 1; }
}

# ── Without shim the direct entry is the right one ───────────────────────

@test "without shim LamBoot's own entry is taken over and recorded, with no second one" {
    export STUB_PARTUUID="$NVS_UUID"
    converted
    nvs_add 0005 debian '\EFI\debian\shimx64.efi' bbbbbbbb-1111-2222-3333-444444444444
    printf '0005,0000' > "$NVS/order"
    oneshot
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    only_entry "$NVS_DIRECT"
    [ "$(nvs_order)" = 0000,0005 ] || { nvs_order >&2; return 1; }
    ! grep -qE -- '--create --disk|--delete-bootnum' "$STUB_LOG"
    grep -qF "$NVS_UUID $NVS_DIRECT" "$(lg_backup_dir)/boot-entry.made"
    grep -q '^outcome present$' "$DONE"
}

# ── Rollback: The partition the entries name goes with it ────────────────

rollback_typed() {
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$(lg_backup_dir)"
}

@test "rollback removes every entry on the ESP the run created, whoever made it, and no other" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    printf 'format 1\npartuuid %s\n' "$NVS_UUID" > "$(lg_backup_dir)/esp-created.txt"
    rm -f "$(lg_backup_dir)/boot-entry.made"
    nvs_add 0001 LamBoot "$NVS_SHIM"
    nvs_add 0002 'My loader' '\EFI\LamBoot\grubx64.efi'
    nvs_add 0005 LamBoot "$NVS_DIRECT" bbbbbbbb-1111-2222-3333-444444444444
    nvs_add 0006 opensuse-secureboot '\EFI\opensuse\shim.efi'
    nvs_add 0007 debian '\EFI\debian\shimx64.efi' bbbbbbbb-1111-2222-3333-444444444444
    uefi; export STUB_PTTYPE_vda=gpt
    rollback_typed
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(nvs_order)" = 0005,0007 ] || { nvs_order >&2; echo "$output" >&2; return 1; }
    [[ "$output" == *"Will remove:   UEFI boot entries Boot0000 (LamBoot: \\EFI\\LamBoot\\lambootx64.efi), Boot0001"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Removed UEFI boot entries: Boot0000"*"Boot0002 (My loader"*"Boot0006 (opensuse-secureboot"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Switch firmware back to Legacy/CSM and reboot"* ]] || { echo "$output" >&2; return 1; }
}

@test "rollback doesn't claim a removal the firmware refused, or one where there is nothing" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    printf 'format 1\npartuuid %s\n' "$NVS_UUID" > "$(lg_backup_dir)/esp-created.txt"
    uefi; export STUB_PTTYPE_vda=gpt STUB_NVRAM_REFUSE=delete
    rollback_typed
    [[ "$output" == *"No UEFI boot entry was removed"* && "$output" == *"refused to delete Boot0000"* ]] || { echo "$output" >&2; return 1; }
}

@test "a rollback from the BIOS boot says that no entry is removed" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    export STUB_PTTYPE_vda=gpt MIG_FIRMWARE=bios
    rollback_typed
    [[ "$output" == *"Will remove:   no UEFI boot entry"*"booted under BIOS"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"UEFI boot entries created by to-uefi"* ]]
}

# ── status and verify say through what LamBoot is started ────────────────

report() {
    uefi; export STUB_PTTYPE_vda=gpt MIG_ESP="$LAMBOOT_ETC_ROOT/boot/efi" STUB_MOUNTED="$LAMBOOT_ETC_ROOT/boot/efi"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$1" --json </dev/null
    finding=$(jq -c --arg id "migrate.$1.boot_chain" '.findings[] | select(.id == $id)' <<<"$output")
}

@test "status and verify say the entry goes through shim" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted; oneshot
    for sub in status verify; do
        report "$sub"
        [[ "$(jq -r .message <<<"$finding")" == *"started through shim (boot entry Boot"* ]] || { echo "$finding" >&2; return 1; }
        [ "$(jq -r .status <<<"$finding")" = pass ]
    done
}

@test "after an unsigned update of LamBoot the chain is still shim, and the older copy is named" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted; oneshot
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot/lambootx64.efi" newer-unsigned
    local sub msg
    for sub in status verify; do
        report "$sub"
        msg=$(jq -r .message <<<"$finding")
        [[ "$msg" == *"started through shim (boot entry Boot"* && "$msg" != *"without shim"* ]] || { echo "$finding" >&2; return 1; }
        [[ "$msg" == *"sudo lamboot-install --update --signed"* ]] || { echo "$finding" >&2; return 1; }
    done
}

@test "after an unsigned update an entry around shim is still reported with its command" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot/lambootx64.efi" newer-unsigned
    report verify
    [ "$(jq -r .status <<<"$finding")" = warn ] || { echo "$finding" >&2; return 1; }
    [[ "$(jq -r .remediation.command <<<"$finding")" == *"efibootmgr --create"* ]] || { echo "$finding" >&2; return 1; }
}

@test "an entry around shim is reported, and the command given puts it right" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    nvs_add 0005 debian '\EFI\debian\shimx64.efi' bbbbbbbb-1111-2222-3333-444444444444
    report status
    [[ "$(jq -r .message <<<"$finding")" == *"directly by boot entry Boot0000"*"Secure Boot"* ]] || { echo "$finding" >&2; return 1; }
    report verify
    [ "$(jq -r .status <<<"$finding")" = warn ] || { echo "$finding" >&2; return 1; }
    cmd=$(jq -r .remediation.command <<<"$finding")
    printf '#!/bin/bash\nexec "$@"\n' > "$BATS_TEST_TMPDIR/stubs/sudo"; chmod +x "$BATS_TEST_TMPDIR/stubs/sudo"
    PATH="$BATS_TEST_TMPDIR/stubs:$PATH" bash -c "$cmd"
    only_entry "$NVS_SHIM" || { echo "$cmd" >&2; return 1; }
    [[ "$(nvs_order)" == *,0005 ]]
    report verify
    [ "$(jq -r .status <<<"$finding")" = pass ] || { echo "$finding" >&2; return 1; }
}

@test "with the shim entry there but second, the command reorders and removes" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    nvs_add 0006 LamBoot "$NVS_SHIM"
    report verify
    cmd=$(jq -r .remediation.command <<<"$finding")
    [[ "$cmd" == "sudo efibootmgr --bootorder 0006,0000 && "* ]] || { echo "$cmd" >&2; return 1; }
}

@test "with no entry the fallback path is what is said" {
    export STUB_PARTUUID="$NVS_UUID"
    with_shim; converted
    rm "$NVS/Boot0000"; : > "$NVS/order"
    report status
    [[ "$(jq -r .message <<<"$finding")" == *"fallback path"*"through shim"* ]] || { echo "$finding" >&2; return 1; }
}
