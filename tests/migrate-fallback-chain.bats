#!/usr/bin/env bats
# A firmware with Secure Boot on and no boot entry starts only
# \EFI\BOOT\BOOTX64.EFI: there goes the distribution's shim with its signed
# GRUB beside it, under the name shim looks for.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    ESPD="$LAMBOOT_ETC_ROOT/boot/efi/EFI"
    export SIGNED_PE="$BATS_TEST_TMPDIR/signed"
    mkdir -p "$SIGNED_PE"
    for n in shim grub mm; do signed_pe "$SIGNED_PE/$n" "$n"; done
    printf "menuentry x {\n\tlinux /boot/vmlinuz-6.12 root=UUID=1111-2222\n}\n" > "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# signed_pe PATH TAG: a fake PE32+ with a certificate table.
signed_pe() {
    migrate_fake_pe "$1" "$2"
    truncate -s 400 "$1"
    printf '\x08\x00\x00\x00' | /usr/bin/dd of="$1" bs=1 seek=300 conv=notrunc status=none
}

# installer FILE...: the distribution's EFI grub-install leaves these in EFI/ID,
# as SOURCE:NAME.
installer() {
    cat > "$BATS_TEST_TMPDIR/stubs/grub-install" <<GI
#!/bin/bash
printf '%s\n' "grub-install \$*" >> "\$STUB_LOG"
if [[ " \$* " == *" --target=i386-pc "* ]]; then exec "$BATS_TEST_TMPDIR/bios-grub-install" "\$@"; fi
for a in "\$@"; do case "\$a" in --efi-directory=*) esp="\${a#*=}" ;; --bootloader-id=*) id="\${a#*=}" ;; esac; done
d="\$LAMBOOT_ETC_ROOT\$esp/EFI/\$id"; mkdir -p "\$d"
for f in $*; do cp "\$SIGNED_PE/\${f%%:*}" "\$d/\${f#*:}"; done
GI
    cp "$BATS_TEST_TMPDIR/stubs/grub-install" "$BATS_TEST_TMPDIR/keep"
    ( lg_stubs ) ; cp "$BATS_TEST_TMPDIR/stubs/grub-install" "$BATS_TEST_TMPDIR/bios-grub-install"
    cp "$BATS_TEST_TMPDIR/keep" "$BATS_TEST_TMPDIR/stubs/grub-install"
}

run_grub() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --esp-size 64 --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"; }
boot_dir_id() { ls "$ESPD" | grep -vxE 'BOOT|LamBoot' | head -1; }

@test "with shim and a signed GRUB the fallback path starts shim, with GRUB and MokManager beside it" {
    installer shim:shimx64.efi grub:grubx64.efi mm:mmx64.efi
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    id=$(boot_dir_id)
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/$id/shimx64.efi"
    cmp "$ESPD/BOOT/grubx64.efi" "$ESPD/$id/grubx64.efi"
    cmp "$ESPD/BOOT/mmx64.efi" "$ESPD/$id/mmx64.efi"
    [ ! -e "$ESPD/BOOT/fbx64.efi" ] && ! ls "$ESPD/BOOT" | grep -qi csv
    [[ "$output" == *"starts shim"* && "$output" != *"Secure Boot must stay off"* ]]
    grep -q '^loader .*shimx64.efi$' "$(lg_backup_dir)/boot-entry.deferred"
}

@test "without shim the fallback path holds GRUB as before and the run says Secure Boot must stay off" {
    installer grub:grubx64.efi
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/$(boot_dir_id)/grubx64.efi"
    [ ! -e "$ESPD/BOOT/grubx64.efi" ]
    [[ "$output" == *"Secure Boot must stay off"* ]]
}

@test "with shim and an unsigned GRUB nothing changes, and the run says Secure Boot must stay off" {
    installer shim:shimx64.efi grub:grubx64.efi
    migrate_fake_pe "$SIGNED_PE/grub" unsigned
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/$(boot_dir_id)/grubx64.efi"
    [[ "$output" == *"Secure Boot must stay off"* ]]
}

populate() { run bash -c 'source "$1"; OPT_BOOTLOADER=grub-efi; GRUB_BOOTLOADER_ID=opensuse; OPT_BACKUP_DIR="$2"; populate_fallback_path; fallback_loader_usable && echo USABLE' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR" </dev/null; }

opensuse_esp() {
    mkdir -p "$ESPD/opensuse"
    cp "$SIGNED_PE/shim" "$ESPD/opensuse/shim.efi"; cp "$SIGNED_PE/grub" "$ESPD/opensuse/grub.efi"
    cp "$SIGNED_PE/mm" "$ESPD/opensuse/MokManager.efi"; echo 'set x' > "$ESPD/opensuse/grub.cfg"
}

@test "openSUSE's shim asks for grub.efi, which needs its grub.cfg beside it" {
    opensuse_esp
    populate
    [[ "$output" == *USABLE* ]] || { echo "$output" >&2; return 1; }
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/opensuse/shim.efi"
    cmp "$ESPD/BOOT/grub.efi" "$ESPD/opensuse/grub.efi"
    cmp "$ESPD/BOOT/grub.cfg" "$ESPD/opensuse/grub.cfg"
    [ -f "$ESPD/BOOT/MokManager.efi" ]
}

@test "shim at the fallback path without what it loads doesn't pass the postcondition" {
    opensuse_esp
    mkdir -p "$ESPD/BOOT"; cp "$ESPD/opensuse/shim.efi" "$ESPD/BOOT/BOOTX64.EFI"; cp "$ESPD/opensuse/grub.efi" "$ESPD/BOOT/grub.efi"
    run bash -c 'source "$1"; fallback_loader_usable && echo USABLE' _ "$MIG_TOOL" </dev/null
    [[ "$output" != *USABLE* ]]
}

@test "rollback removes what was added at the fallback path and nothing that was there" {
    installer shim:shimx64.efi grub:grubx64.efi mm:mmx64.efi
    mkdir -p "$ESPD/BOOT"; echo other > "$ESPD/BOOT/other.efi"; echo foreign > "$ESPD/BOOT/BOOTX64.EFI"
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    export STUB_PTTYPE_vda=gpt
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$(lg_backup_dir)"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ ! -e "$ESPD/BOOT/grubx64.efi" ] && [ ! -e "$ESPD/BOOT/mmx64.efi" ]
    [ -f "$ESPD/BOOT/other.efi" ] && [ -f "$ESPD/BOOT/BOOTX64.EFI" ]
}
