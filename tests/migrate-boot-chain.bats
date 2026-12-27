#!/usr/bin/env bats
# to-uefi --bootloader lamboot installs shim and the signed LamBoot when they
# are there, and says before converting when Secure Boot has to stay off.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers
load fixtures/small/lamboot-install-stub

setup() {
    lg_setup
    DIST="$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot"
    migrate_fake_pe "$DIST/lambootx64.efi" unsigned
    ESPD="$LAMBOOT_ETC_ROOT/boot/efi/EFI"
    lbi_stub_write "$BATS_TEST_TMPDIR/stubs/lamboot-install"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

signed_dist() { migrate_fake_pe "$DIST/lambootx64-signed.efi" signed; lbi_sign "$DIST/lambootx64-signed.efi"; }
distro_shim() {
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/lib/shim/shimx64.efi.signed" shim
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/lib/shim/mmx64.efi.signed" mm
}

@test "with the signed files the conversion installs shim and the signed LamBoot, at the fallback path too" {
    signed_dist; distro_shim
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^lamboot-install --set-default --signed --no-efi-entry$' "$STUB_LOG"
    cmp "$ESPD/LamBoot/shimx64.efi" "$LAMBOOT_ETC_ROOT/usr/lib/shim/shimx64.efi.signed"
    cmp "$ESPD/LamBoot/grubx64.efi" "$DIST/lambootx64-signed.efi"
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/LamBoot/shimx64.efi"
    cmp "$ESPD/BOOT/grubx64.efi" "$DIST/lambootx64-signed.efi"
    [ -f "$ESPD/LamBoot/mmx64.efi" ] && [ -f "$ESPD/BOOT/mmx64.efi" ]
    grep -q '^loader \\EFI\\LamBoot\\shimx64.efi$' "$(lg_backup_dir)/boot-entry.deferred"
    [[ "$output" == *"through shim"* && "$output" == *"certificate"* ]]
}

@test "with only the unsigned binary the warning comes before the conversion, in the dry run and at the end" {
    run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 --dry-run <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"
    [[ "$output" == *"Secure Boot must stay off"* ]] || { echo "$output" >&2; return 1; }
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^lamboot-install --set-default --no-efi-entry$' "$STUB_LOG"
    [ ! -e "$ESPD/LamBoot/shimx64.efi" ]
    [ "$(grep -c 'Secure Boot must stay off' <<<"$output")" -ge 2 ]
    [ "$(sed -n '/Secure Boot must stay off/=' <<<"$output" | head -1)" -lt "$(sed -n '/Phase 4/=' <<<"$output" | head -1)" ]
}

@test "preflight reports the chain and records the unsigned case as a finding" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method A --disk "$ROOTDISK" --esp-size 64 --bootloader lamboot --json </dev/null
    [ "$(echo "$output" | jq -r '.findings[] | select(.id == "migrate.preflight.boot_chain") | .status')" = warn ]
    signed_dist; distro_shim
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method A --disk "$ROOTDISK" --esp-size 64 --bootloader lamboot --json </dev/null
    [ "$(echo "$output" | jq -r '.findings[] | select(.id == "migrate.preflight.boot_chain") | .context.chain')" = shim ]
}

@test "Method B passes --signed to lamboot-install in the target" {
    export LG_TARGET_TREE="$BATS_TEST_TMPDIR/target" STUB_PARTS="$VDB 0\n${VDB}1 1" STUB_SIZE_vdb=3145728 STUB_UUID_vdb1=1111-2222
    export STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    : > "$STUB_ROOT_SOURCE"; : > "${VDB}1"; lg_grub_disk "$VDB"
    t="$LG_TARGET_TREE"
    mkdir -p "$t/etc" "$t/usr/bin" "$t/usr/sbin" "$t/usr/lib/grub/i386-pc" "$t/usr/share/lamboot/EFI/LamBoot"
    mkdir -p "$t/usr/bin"; : > "$t/usr/bin/apt-get"; chmod +x "$t/usr/bin/apt-get"
    printf 'ID=debian\n' > "$t/etc/os-release"; printf 'UUID=1111-2222 / ext4 defaults 0 1\n' > "$t/etc/fstab"
    : > "$t/usr/lib/grub/i386-pc/normal.mod"
    printf '#!/bin/sh\n' > "$t/usr/sbin/grub-install"; printf '#!/bin/sh\n' > "$t/usr/bin/lamboot-install"
    chmod +x "$t/usr/sbin/grub-install" "$t/usr/bin/lamboot-install"
    : > "$t/usr/share/lamboot/EFI/LamBoot/lambootx64.efi"; : > "$t/usr/share/lamboot/EFI/LamBoot/lambootx64-signed.efi"
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --bootloader lamboot --esp-size 64 --skip-verify --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    grep -q '^chroot [^ ]* lamboot-install --set-default --signed --no-efi-entry$' "$STUB_LOG" || { echo "$output" >&2; return 1; }
}

chain_said() {
    export MIG_FIRMWARE=uefi STUB_PTTYPE_vda=gpt MIG_ESP="$LAMBOOT_ETC_ROOT/boot/efi"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$1" </dev/null
}

@test "status and verify say which chain is installed" {
    migrate_fake_pe "$ESPD/LamBoot/lambootx64.efi" unsigned
    chain_said status
    [[ "$output" == *"unsigned LamBoot"* ]] || { echo "$output" >&2; return 1; }
    migrate_fake_pe "$ESPD/LamBoot/shimx64.efi" shim
    cp "$ESPD/LamBoot/lambootx64.efi" "$ESPD/LamBoot/grubx64.efi"
    export STUB_EFIBOOTMGR='BootOrder: 0001\nBoot0001* LamBoot\tHD(1,GPT,x)/File(\\EFI\\LamBoot\\shimx64.efi)'
    chain_said status
    [[ "$output" == *"through shim"* ]] || { echo "$output" >&2; return 1; }
    chain_said verify
    [[ "$output" == *"through shim"* ]] || { echo "$output" >&2; return 1; }
}

# ── what lamboot-install answered ───────────────────────────────────────

FIRSTBOOT=(etc/systemd/system/multi-user.target.wants/lamboot-first-boot.service
    usr/lib/systemd/system/lamboot-first-boot.service etc/lamboot/first-boot-nvram.sh)

one_maker_of_the_entry() {
    local f
    for f in "${FIRSTBOOT[@]}"; do
        [ ! -e "$LAMBOOT_ETC_ROOT/$f" ] && [ ! -L "$LAMBOOT_ETC_ROOT/$f" ] || { echo "still armed: $f" >&2; return 1; }
    done
    grep -q '^loader \\EFI\\LamBoot\\' "$(lg_backup_dir)/boot-entry.deferred"
}

finished() {
    cmp -s "$ESPD/BOOT/BOOTX64.EFI" "$ESPD/LamBoot/shimx64.efi" && [ -f "$(lg_backup_dir)/phase-9.done" ]
}

@test "the deferred entry alone is no warning, and only the conversion's one-shot is armed" {
    signed_dist; distro_shim
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    finished
    one_maker_of_the_entry
    [[ "$output" != *"left to do"* ]]
}

@test "an installer that defers in spite of --no-efi-entry has its service taken away, and exit 2 stays silent" {
    signed_dist; distro_shim
    export STUB_LBI=deferred
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    finished
    one_maker_of_the_entry
    [[ "$output" != *"left to do"* ]]
}

@test "a first-boot service that was there before the run isn't removed" {
    signed_dist; distro_shim
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    echo mine > "$LAMBOOT_ETC_ROOT/etc/lamboot/first-boot-nvram.sh"
    lg_run --yes
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/lamboot/first-boot-nvram.sh")" = mine ]
}

@test "a partial install with its files there finishes the conversion, shows the warnings and ends with 2" {
    signed_dist; distro_shim
    migrate_fake_pe "$DIST/db.der" cert
    export STUB_LBI=partial STUB_LBI_WARN='WARNING: Failed to install lamboot-mark-success.service'
    lg_run --yes
    [ "$status" -eq 2 ] || { echo "$status $output" >&2; return 1; }
    finished
    [[ "$output" == *"something left to do"* && "$output" == *"Failed to install lamboot-mark-success.service"* ]]
    cmp "$ESPD/LamBoot/db.der" "$DIST/db.der"
    [[ "$output" == *"mokutil --import /boot/efi/EFI/LamBoot/db.der"* ]]
}

@test "exit 2 with the loader missing is a failure that names the state and the way on" {
    signed_dist; distro_shim
    export STUB_LBI=missing
    lg_run --yes
    [ "$status" -eq 1 ] || { echo "$status $output" >&2; return 1; }
    [[ "$output" == *"missing: EFI/LamBoot/lambootx64.efi"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"does NOT boot under UEFI"* && "$output" == *"still boots under Legacy"* ]]
    [[ "$output" == *"--stage bootloader --backup-dir $(lg_backup_dir)"* ]]
}

@test "an installer that refuses a BIOS-booted system is run again with --force" {
    signed_dist; distro_shim
    export STUB_LBI=bios-refuses
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$status $output" >&2; return 1; }
    finished
    grep -q '^lamboot-install --set-default --signed --no-efi-entry --force$' "$STUB_LOG"
}

@test "the dry run says one thing about shim before the shim package is there" {
    signed_dist
    lg_run --dry-run
    [[ "$output" == *"through shim"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"no shim was found"* ]] || { echo "$output" >&2; return 1; }
}

@test "the enrollment steps name the boot that shows MokManager" {
    signed_dist; distro_shim
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Secure Boot off and let it reach the login"*"boot entry LamBoot"*"mokutil --import"*"reboot with Secure Boot still off"*"MokManager screen that shim shows at that boot"*"switch Secure Boot on"* ]] || { echo "$output" >&2; return 1; }
}

@test "the enrollment steps say what happens when Secure Boot is switched on too early" {
    signed_dist; distro_shim
    lg_run --yes
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Switched on before that, nothing on this disk starts"*"no boot entry starts GRUB"*"switch Secure Boot off again"* ]] || { echo "$output" >&2; return 1; }
}
