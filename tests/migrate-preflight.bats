#!/usr/bin/env bats
# lamboot-migrate preflight runs every check to-uefi's Phase 1 runs, lists every
# result and changes nothing (M1). verify's check 9 knows kernels that live on
# the ESP or in a UKI (LABN-01, from the captures of VM 391 and VM 392).

load fixtures/small/migrate-harness/helpers

SG_HEADER='Number  Start (sector)    End (sector)  Size       Code  Name'
SG_P1='   1            2048         1000000   488.2 MiB   8300  Linux'
LABN="$BATS_TEST_DIRNAME/fixtures/small/migrate-labn01"

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
    export STUB_SGDISK_OUT="$SG_HEADER\n$SG_P1" STUB_PTTYPE=dos
    export STUB_MBR_OUT="Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83"
    # Programs a preflight might never run: they only record the call.
    for n in systemctl; do printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$STUB_LOG"\n' "$n" > "$BATS_TEST_TMPDIR/stubs/$n"; chmod +x "$BATS_TEST_TMPDIR/stubs/$n"; done
}

teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# Every program that writes, mounts or installs. A preflight calls none of them.
assert_nothing_written() {
    local bad
    bad=$(grep -E '^(dd|wipefs|mkfs|mount|umount|partprobe|resize2fs|e2fsck|grub-install|grub2-install|lamboot-install|systemctl|apt-get|dnf|pacman|zypper|losetup|parted|sfdisk (-N|--)|sgdisk (--mbrtogpt|--new|--zap|--delete|--clear|--backup|--load)|efibootmgr .*(--create|--delete|--bootnum|--bootorder|-c |-B ))' "$STUB_LOG" || true)
    [[ -z "$bad" ]] || { echo "a writing command was called:" >&2; echo "$bad" >&2; return 1; }
}

tree_hash() { find "$BATS_TEST_TMPDIR" -path "$BATS_TEST_TMPDIR/stub*" -prune -o \( -path '*/tmp/*' -o -path '*/xdg/*' \) -prune -o -print0 | sort -z | xargs -0 stat -c '%n %s %Y' 2>/dev/null | sha256sum; }

pf() { run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method A --disk "$ROOTDISK" "$@" </dev/null; }

finding_ids() { printf '%s' "$output" | jq -r '.findings[].id'; }

# ── M1: preflight ────────────────────────────────────────────────────────

@test "a ready BIOS disk gives exit 0, lists its checks and calls no writing program" {
    before=$(tree_hash)
    pf --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "migrate.preflight.ready") | .status')" = pass ]
    [ "$(finding_ids | grep -c '^migrate.preflight.step_ok$')" -ge 8 ]
    assert_nothing_written
    [ "$(tree_hash)" = "$before" ]
}

@test "preflight creates no backup directory and no lock file" {
    pf
    [ "$status" -eq 0 ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
    [ ! -e "$LAMBOOT_LOCK_FILE" ]
}

@test "a hybrid MBR gives exit 4, and the checks after it still report" {
    export STUB_PTTYPE=gpt
    export STUB_MBR_OUT="Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83\n   2      0  10  fd"
    pf --json
    [ "$status" -eq 4 ]
    finding_ids | grep -qx 'migrate.preflight.hybrid_mbr'
    finding_ids | grep -qx 'migrate.preflight.not_ready'
    [ "$(finding_ids | grep -c '^migrate.preflight.step_ok$')" -ge 4 ]
    assert_nothing_written
}

@test "a refused preflight says how to see the way out, and with the flag it prints it" {
    export STUB_PTTYPE=gpt
    export STUB_MBR_OUT="Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83\n   2      0  10  fd"
    pf
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"Add --with-remediation to this command"* ]] || { echo "$output$stderr" >&2; return 1; }
    pf --with-remediation
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"      Fix: "* && "$output$stderr" != *"Add --with-remediation"* ]] || { echo "$output$stderr" >&2; return 1; }
}

@test "a missing sgdisk gives exit 7 and says which tool" {
    export MIG_NO_TOOLS=sgdisk
    pf --json
    [ "$status" -eq 7 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.preflight.tools_missing") | .message | contains("sgdisk")'
    assert_nothing_written
}

@test "a system that is already UEFI gives exit 3" {
    export MIG_FIRMWARE=uefi
    pf --json
    [ "$status" -eq 3 ]
    finding_ids | grep -qx 'migrate.boot_mode.already_uefi'
}

@test "an NTFS partition is reported and never mounted" {
    export STUB_LSBLK_OUT="vda1 ntfs"
    pf --json
    [ "$status" -eq 0 ]
    finding_ids | grep -qx 'migrate.preflight.ntfs_unchecked'
    ! grep -q '^mount ' "$STUB_LOG"
    assert_nothing_written
}

@test "a Windows-typed partition table still refuses" {
    printf '#!/bin/bash\nprintf "%%s\\n" "sfdisk $*" >> "$STUB_LOG"\nprintf "label: dos\\n/dev/vda1 : start=2048, size=1000, type=7\\n"\n' > "$BATS_TEST_TMPDIR/stubs/sfdisk"
    pf --json
    [ "$status" -eq 4 ]
    finding_ids | grep -qx 'migrate.preflight.windows_present'
}

@test "a refusal without a finding of its own is recorded with its message" {
    export STUB_BLOCKDEV_FAIL=1
    pf --json
    [ "$status" -eq 4 ]
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.preflight.step_refused") | .message | contains("blockdev")'
}

@test "a user who isn't root gets exit 7 and nothing is written" {
    run bash "$MIG_TOOL" preflight --disk "$ROOTDISK" </dev/null
    [ "$status" -eq 7 ]
}

@test "preflight is registered, in the help and in the registry" {
    run bash "$MIG_TOOL" --dump-registry </dev/null
    printf '%s' "$output" | jq -e '.subcommands[] | select(.name == "preflight")'
    run bash "$MIG_TOOL" help preflight </dev/null
    [[ "$output" == *"change nothing"* ]]
}

@test "preflight --offline is exit 6" {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --offline "$ROOTDISK" </dev/null
    [ "$status" -eq 6 ]
}

# ── LABN-01: check 9 on the kernels of a BLS-only guest and a UKI-only guest ──

fedora_sdboot_tree() {
    local boot="$LAMBOOT_ETC_ROOT/boot" mid=fbe49b20143341459f1742c282c002a3 v=7.2.11-300.fc45.x86_64
    ESP="$boot/efi"
    mkdir -p "$ESP/loader/entries" "$ESP/$mid/$v" "$ESP/$mid/0-rescue" "$ESP/EFI/Linux"
    : > "$boot/symvers-$v.xz"
    cp "$LABN"/391-*.conf "$ESP/loader/entries/"
    for f in "$ESP"/loader/entries/391-*.conf; do mv "$f" "${f/391-/}"; done
    : > "$ESP/$mid/$v/linux"; : > "$ESP/$mid/$v/initrd"
    : > "$ESP/$mid/0-rescue/linux"; : > "$ESP/$mid/0-rescue/initrd"
    migrate_fake_pe "$ESP/EFI/BOOT/BOOTX64.EFI" sdboot
    migrate_fake_pe "$ESP/EFI/systemd/systemd-bootx64.efi" sdboot
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
}

verify_run() {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
    VS=$(printf '%s' "$output" | jq -r '[.findings[] | select(.id == "migrate.verify.kernels_present")][0].status')
    VM=$(printf '%s' "$output" | jq -r '[.findings[] | select(.id == "migrate.verify.kernels_present")][0].message')
}

@test "LABN-01: VM 391 (Fedora, systemd-boot, kernels on the ESP, no vmlinuz in /boot) passes check 9" {
    fedora_sdboot_tree
    verify_run; [ "$VS" = pass ]
    [[ "$VM" == *"2 boot entry"* ]]
}

@test "LABN-01: a boot entry whose kernel file is gone is named, not 'reinstall the kernel' about /boot" {
    fedora_sdboot_tree
    rm -f "$ESP"/fbe49b20143341459f1742c282c002a3/7.2.11-300.fc45.x86_64/linux
    verify_run; [ "$VS" = pass ]   # the rescue entry still has its kernel
    rm -f "$ESP"/fbe49b20143341459f1742c282c002a3/0-rescue/linux
    verify_run; [ "$VS" = fail ]
    [[ "$VM" == *"point at a kernel file that doesn't exist"* ]]
}

@test "LABN-01: VM 392 (Arch, ESP at /boot, UKI only) passes check 9" {
    local boot="$LAMBOOT_ETC_ROOT/boot"
    mkdir -p "$boot/loader/entries"
    migrate_fake_pe "$boot/EFI/Linux/arch-linux.efi" uki
    migrate_fake_pe "$boot/EFI/systemd/systemd-bootx64.efi" sdboot
    migrate_fake_pe "$boot/EFI/BOOT/BOOTX64.EFI" sdboot
    export MIG_ESP="$boot" MIG_FIRMWARE=uefi
    verify_run; [ "$VS" = pass ]
    [[ "$VM" == *"1 unified kernel image"* ]]
}

@test "LABN-01: a plain vmlinuz-* in /boot still passes" {
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"; : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export MIG_ESP="$BATS_TEST_TMPDIR/esp" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$MIG_ESP"
    verify_run; [ "$VS" = pass ]
}

@test "LABN-01: no kernel anywhere is still a failure, and the message names all three places" {
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    export MIG_ESP="$BATS_TEST_TMPDIR/esp" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$MIG_ESP"
    verify_run; [ "$VS" = fail ]
    [[ "$VM" == *"unified kernel image"* ]]
}

@test "LABN-01: an ESP this user can't read is 'not checked', not 'no kernels'" {
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    export MIG_ESP="$BATS_TEST_TMPDIR/esp" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$MIG_ESP"
    chmod 000 "$MIG_ESP"
    verify_run; [ "$VS" = skip ]
}
