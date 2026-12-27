#!/usr/bin/env bats
# to-lamboot reads lamboot-install's exit 2 as installed with something left to
# do, and never restarts into a LamBoot that Secure Boot would refuse.

load fixtures/small/migrate-grub-harness/helpers
load fixtures/small/migrate-harness/helpers
load fixtures/small/lamboot-install-stub
load fixtures/small/lamboot-nvram-stub

setup() {
    mgr_setup
    export STUB_LBI_ESP="$ESP"
    local dist="$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot"
    migrate_fake_pe "$dist/lambootx64-signed.efi" signed
    lbi_sign "$dist/lambootx64-signed.efi"
    lbi_stub_write "$T/stubs/lamboot-install"
    rm -f "$T/stubs/mokutil" "$T/stubs/systemctl" # links to the shared stub
    cat > "$T/stubs/mokutil" <<'MOK'
#!/bin/bash
case "$1" in
    --sb-state) echo "SecureBoot ${STUB_SB:-disabled}" ;;
    --list-enrolled) echo "${STUB_MOK_ENROLLED:-}" ;;
    --list-new) echo "${STUB_MOK_NEW:-}" ;;
esac
MOK
    printf '#!/bin/bash\nprintf "systemctl %%s\\n" "$*" >> "$STUB_LOG"\n' > "$T/stubs/systemctl"
    chmod +x "$T/stubs/mokutil" "$T/stubs/systemctl"
    export STUB_LBI=partial
    export STUB_LBI_WARN='WARNING: mokutil --import failed. Enroll manually later with:\nWARNING:   sudo mokutil --import /boot/efi/EFI/LamBoot/db.der'
}

restarted() { grep -q '^systemctl reboot' "$STUB_LOG"; }

@test "a partial install is reported as installed, with the warnings and exit 2" {
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"something left to do"* && "$stderr" == *"mokutil --import failed"* ]]
    [[ "$stderr" == *"LamBoot installed. Reboot to test."* ]]
}

@test "--json prints the envelope and nothing else, whatever lamboot-install prints" {
    # The real lamboot-install reports its phases on stdout.
    mv "$T/stubs/lamboot-install" "$T/stubs/lamboot-install.quiet"
    printf '#!/bin/bash\necho "Phase 1: Detecting environment..."\nexec "$0.quiet" "$@"\n' > "$T/stubs/lamboot-install"
    chmod +x "$T/stubs/lamboot-install"
    mgr_run --json to-lamboot
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    jq -e '.tool == "lamboot-migrate"' <<< "$output"
    [ "$(jq -s length <<< "$output")" -eq 1 ]
    [[ "$stderr" == *"Phase 1: Detecting environment"* ]]
}

@test "exit 2 with the loader missing is a failure" {
    export STUB_LBI=missing
    rm -f "$ESP/EFI/LamBoot/lambootx64.efi"
    mgr_run to-lamboot
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"missing: EFI/LamBoot/lambootx64.efi"* && "$stderr" == *"GRUB is untouched"* ]]
}

@test "with Secure Boot on and no certificate, --reboot doesn't restart" {
    export STUB_SB=enabled
    mgr_run to-lamboot --reboot --yes
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    ! restarted
    [[ "$stderr" == *"can't start until its certificate is enrolled"* ]]
}

@test "with the certificate enrolled, the same partial install restarts when asked" {
    export STUB_SB=enabled STUB_MOK_ENROLLED='CN=LamBoot Release Signing'
    mgr_run to-lamboot --reboot --yes
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    restarted
}

@test "the certificate is named before lamboot-install runs, in the dry run too" {
    export STUB_SB=enabled
    mgr_run to-lamboot --dry-run
    [[ "$stderr" == *"certificate isn't enrolled"* ]]
}

@test "a partial install with --remove-grub and no certificate arms nothing, since LamBoot isn't the default" {
    export STUB_SB=enabled
    mgr_run to-lamboot --remove-grub
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    [ ! -e "$(grt_armed_file)" ]
    mgr_no_removal
    [[ "$stderr" == *"GRUB stays and no removal is armed"* && "$stderr" != *"Reboot to test"* ]]
}

@test "a partial install with --remove-grub and the certificate enrolled arms the proof-gated removal" {
    export STUB_SB=enabled STUB_MOK_ENROLLED='CN=LamBoot Release Signing'
    mgr_run to-lamboot --remove-grub
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    [ -f "$(grt_armed_file)" ]
    mgr_no_removal
}

# ── LamBoot's own direct entry, with shim installed ──────────────────────

OTHER=bbbbbbbb-1111-2222-3333-444444444444

# direct_already: shim beside LamBoot on the ESP, GRUB first in BootOrder and
# the entry LamBoot made for itself second.
direct_already() {
    export STUB_LBI="" STUB_SB="${1:-disabled}"
    mkdir -p "$ESP/EFI/LamBoot" "$T/real"
    printf 'shim\n' > "$ESP/EFI/LamBoot/shimx64.efi"
    cp "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64-signed.efi" "$ESP/EFI/LamBoot/lambootx64.efi"
    cp "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64-signed.efi" "$ESP/EFI/LamBoot/grubx64.efi"
    nvs_setup
    nvs_add 0005 debian '\EFI\debian\shimx64.efi'
    nvs_add 0000 LamBoot "$NVS_DIRECT"
    local n
    for n in findmnt lsblk; do
        ln -s "$(readlink -f "$T/stubs/$n")" "$T/real/$n"
        rm "$T/stubs/$n"
    done
    cat > "$T/stubs/findmnt" <<STUB
#!/bin/bash
[[ "\$*" != "-n -o SOURCE --mountpoint $ESP" ]] || { echo /dev/fake2; exit 0; }
exec "$T/real/findmnt" "\$@"
STUB
    cat > "$T/stubs/lsblk" <<STUB
#!/bin/bash
case "\$*" in
    "-dnrpo PKNAME /dev/fake2") echo /dev/fake ;;
    "-lnpo NAME,PARTN /dev/fake"|"-lnpo NAME,PARTN -- /dev/fake") echo "/dev/fake2 2" ;;
    *) exec "$T/real/lsblk" "\$@" ;;
esac
STUB
    printf '#!/bin/bash\necho %s\n' "$NVS_UUID" > "$T/stubs/blkid"
    chmod +x "$T/stubs/findmnt" "$T/stubs/lsblk" "$T/stubs/blkid"
}

# Through the environment: gawk reads the backslashes of a -v value as escapes.
shim_num() { nvs_entries | L="$NVS_SHIM" awk '$2 == ENVIRON["L"] { print $1 }'; }
backup_of_run() { ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-to-lamboot-*; }

@test "to-lamboot replaces LamBoot's direct entry with one through shim, first, and records it" {
    direct_already
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [ "$(nvs_entries | awk '{print $2}')" = "$NVS_SHIM" ]
    [ "$(nvs_order)" = "$(shim_num),0005" ]
    [[ "$stderr" == *"starts $NVS_SHIM and is first in BootOrder; removed Boot0000"* ]]
    grep -qF "$NVS_UUID $NVS_SHIM" "$(backup_of_run)/boot-entry.made"
    grep -qF "Boot0000 $NVS_DIRECT" "$(backup_of_run)/boot-entry.removed"
    [[ "$stderr" == *"lamboot-install --remove"*"replaced Boot0000"* ]]
}

@test "the dry run of to-lamboot names the direct entry it replaces and writes nothing" {
    direct_already
    mgr_run to-lamboot --dry-run
    echo "$stderr" >&2
    [[ "$stderr" == *"Boot0000 starts LamBoot without shim"*"removed"* ]]
    [ "$(nvs_order)" = 0005,0000 ]
    ! grep -qE -- '^efibootmgr .*(--create|--delete-bootnum|--bootorder)' "$STUB_LOG"
}

@test "to-lamboot leaves a direct entry alone on another partition, or without shim" {
    direct_already
    rm "$NVS/Boot0000"; printf 0005 > "$NVS/order"
    nvs_add 0001 LamBoot "$NVS_DIRECT" "$OTHER"
    mgr_run to-lamboot
    [ "$(nvs_order)" = 0005,0001 ]
    nvs_add 0000 LamBoot "$NVS_DIRECT"
    rm "$ESP/EFI/LamBoot/shimx64.efi"
    mgr_run to-lamboot
    [ "$(nvs_order)" = 0005,0001,0000 ]
}

@test "with Secure Boot on and no certificate, what boots today stays first" {
    direct_already enabled
    mgr_run to-lamboot --reboot --yes
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    ! restarted
    [ "$(nvs_order)" = "0005,$(shim_num)" ]
    [ ! -e "$NVS/Boot0000" ]
    [[ "$stderr" == *"mokutil --import"*"efibootmgr --bootnext $(shim_num)"*"to-lamboot again"* ]]
}

@test "with no certificate and the direct entry first today, it stays first" {
    direct_already enabled
    printf '0000,0005' > "$NVS/order"
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$(nvs_order)" = "0000,$(shim_num),0005" ]
}

# ── Secure Boot on, certificate not enrolled: The guard ──────────────────

# grub_boots_today: GRUB's entry first, no entry of LamBoot, shim beside it.
grub_boots_today() {
    direct_already "${1:-enabled}"
    rm "$NVS/Boot0000"
    printf 0005 > "$NVS/order"
    export STUB_LBI_NVRAM=1
    GUARD="$LAMBOOT_ETC_ROOT/etc/lamboot/bootorder-guard.conf"
}

two_reboots_stay_with_grub() {
    local i
    for i in 1 2; do
        nvs_boot
        [ "$NVS_BOOTED" = 0005 ] || { echo "boot $i started $NVS_BOOTED, order $(nvs_order)" >&2; return 1; }
    done
    [[ "$(nvs_order)" == 0005,* ]]
}

@test "without the certificate to-lamboot arms no guard, and two reboots start what booted before" {
    grub_boots_today
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    grep -q '^lamboot-install .*--no-make-default' "$STUB_LOG"
    [ ! -e "$GUARD" ]
    two_reboots_stay_with_grub
}

@test "a pending request is not an enrolled certificate, and BootNext is the way to MokManager" {
    export STUB_MOK_NEW='CN=LamBoot Release Signing'
    grub_boots_today
    : > "$NVS/moknew"
    mgr_run to-lamboot --reboot --yes
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    ! restarted
    [[ "$stderr" == *"request is waiting"*"efibootmgr --bootnext $(shim_num)"* ]]
    two_reboots_stay_with_grub
    efibootmgr --bootnext "$(shim_num)"
    nvs_boot miss
    [ "$NVS_MOKMANAGER" -eq 1 ]
    two_reboots_stay_with_grub
}

@test "after the enrollment to-lamboot again makes LamBoot the default, with its guard" {
    grub_boots_today
    mgr_run to-lamboot
    : > "$NVS/moknew"
    efibootmgr --bootnext "$(shim_num)"
    nvs_boot enroll
    export STUB_MOK_ENROLLED='CN=LamBoot Release Signing'
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    [ -e "$GUARD" ]
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/lamboot/no-make-default" ]
    nvs_boot; [ "$NVS_BOOTED" = "$(shim_num)" ]
    nvs_boot; [ "$NVS_BOOTED" = "$(shim_num)" ]
}

@test "a guard that was there before the run is taken away only with that said" {
    grub_boots_today
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    : > "$GUARD"
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ ! -e "$GUARD" ]
    [[ "$stderr" == *"BootOrder guard that was there is removed"*"to-lamboot again"* ]]
}

@test "the dry run says that a real run removes the guard, and leaves it" {
    grub_boots_today
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    : > "$GUARD"
    mgr_run to-lamboot --dry-run
    echo "$stderr" >&2
    [ -e "$GUARD" ]
    [[ "$stderr" == *"A real run removes the BootOrder guard"* && "$stderr" != *"that was there is removed"* ]]
}

@test "the dry run speaks of no guard where there is none, or where the certificate is enrolled" {
    grub_boots_today
    mgr_run to-lamboot --dry-run
    [[ "$stderr" != *"real run removes the BootOrder guard"* ]] || { echo "$stderr" >&2; return 1; }
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    : > "$GUARD"
    export STUB_MOK_ENROLLED='CN=LamBoot Release Signing'
    mgr_run to-lamboot --dry-run
    [[ "$stderr" != *"real run removes the BootOrder guard"* ]] || { echo "$stderr" >&2; return 1; }
}

@test "with LamBoot already first and no certificate, it isn't said that something else boots" {
    grub_boots_today
    nvs_add 0006 LamBoot "$NVS_SHIM"
    printf '0006,0005' > "$NVS/order"
    mgr_run to-lamboot
    echo "$stderr" >&2
    [ "$(nvs_order)" = 0006,0005 ]
    [[ "$stderr" == *"Boot0006 is first in BootOrder already"*"before the next restart"* ]]
    [[ "$stderr" != *"stays first"* ]]
}

@test "with no certificate --remove-grub=now removes nothing and arms nothing" {
    grub_boots_today
    mgr_run_typed remove-grub to-lamboot --remove-grub=now
    echo "$stderr" >&2
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"GRUB stays"* ]]
    [ -f "$ESP/EFI/debian/grubx64.efi" ]
    [ -e "$NVS/Boot0005" ]
    [[ "$stderr" != *"GRUB is removed"* ]]
    two_reboots_stay_with_grub
}

@test "with Secure Boot off LamBoot is the default as before" {
    grub_boots_today disabled
    mgr_run to-lamboot
    [ "$status" -eq 0 ]
    [ -e "$GUARD" ]
    nvs_boot; [ "$NVS_BOOTED" = "$(shim_num)" ]
}

# ── What the run says about itself ───────────────────────────────────────

as_root_runs() {
    printf '#!/bin/bash\nexec "$@"\n' > "$T/stubs/sudo"
    chmod +x "$T/stubs/sudo"
    PATH="$T/stubs:$PATH" bash -c "$1"
}

@test "the undo text says what --remove takes away, and its command brings the direct entry back" {
    direct_already
    mgr_run to-lamboot
    echo "$stderr" >&2
    [[ "$stderr" == *"removes LamBoot altogether, also an installation that was there before this run"* ]]
    cmd=$(sed -n 's/.*To put that entry back and keep LamBoot: \(sudo efibootmgr .*--bootorder [0-9A-F,]*\).*/\1/p' <<<"$stderr")
    [ -n "$cmd" ]
    as_root_runs "$cmd"
    [ "$(nvs_order)" = 0005,0000 ] || { nvs_order >&2; return 1; }
    [ "$(nvs_entries)" = "0000 $NVS_DIRECT" ]
}

@test "the dry run names no undo and no backup folder for one" {
    direct_already
    mgr_run to-lamboot --dry-run
    echo "$stderr" >&2
    [[ "$stderr" != *"To undo this"* && "$stderr" != *"are saved in"* ]]
    [[ "$stderr" == *"a real run saves the boot entries first and says how to undo it"* ]]
}

@test "efibootmgr's same-label warning stays out of the output" {
    direct_already
    mgr_run to-lamboot
    [ "$status" -eq 0 ]
    [[ "$output$stderr" != *"has same label"* ]] || { echo "$stderr" >&2; return 1; }
}

@test "what efibootmgr says about a refused entry is still shown" {
    direct_already
    export STUB_NVRAM_REFUSE=create
    mgr_run to-lamboot
    [[ "$stderr" == *"No space left on device"* && "$stderr" == *"refused the new entry"* ]] || { echo "$stderr" >&2; return 1; }
}

@test "the steps say that a missed MokManager screen needs a restart first" {
    grub_boots_today
    mgr_run to-lamboot
    [[ "$stderr" == *"A missed screen drops the request"*"power the machine off and on, which starts what booted before"* ]] || { echo "$stderr" >&2; return 1; }
}

# ── a system that starts only from unified kernel images ─────────────────

@test "a system with only unified kernel images and no initrd is refused before anything is written, dry run too" {
    mkdir -p "$ESP/EFI/Linux" "$LAMBOOT_ETC_ROOT/boot"
    find "$ESP" "$LAMBOOT_ETC_ROOT/boot" -type f \( -iname 'initrd*' -o -iname 'initramfs*' \) -delete
    : > "$ESP/EFI/Linux/arch-linux.efi"
    local how
    for how in "" --dry-run "--remove-grub --yes"; do
        : > "$STUB_LOG"
        # shellcheck disable=SC2086
        mgr_run to-lamboot $how
        [ "$status" -eq 4 ] || { echo "$how: $status $stderr" >&2; return 1; }
        [[ "$stderr" == *"starts only from unified kernel images"*"Nothing was changed"* ]]
        ! grep -q '^lamboot-install' "$STUB_LOG"
        [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT" 2>/dev/null)" ]
    done
}

@test "a unified kernel image beside a kernel with its initrd is no reason to refuse, wherever the initrd is" {
    mkdir -p "$ESP/EFI/Linux" "$LAMBOOT_ETC_ROOT/boot"
    : > "$ESP/EFI/Linux/arch-linux.efi"
    local where
    for where in "$LAMBOOT_ETC_ROOT/boot/initramfs-linux.img" "$ESP/0123456789abcdef/6.12/initrd"; do
        find "$ESP" "$LAMBOOT_ETC_ROOT/boot" -type f \( -iname 'initrd*' -o -iname 'initramfs*' \) -delete
        mkdir -p "$(dirname "$where")"; : > "$where"
        mgr_run to-lamboot --dry-run
        [[ "$stderr" != *"starts only from unified kernel images"* ]] || { echo "$where: $stderr" >&2; return 1; }
    done
}
