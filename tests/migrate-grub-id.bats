#!/usr/bin/env bats
# lamboot-migrate: the EFI directory GRUB is installed into comes from the
# system being converted, as its own grub-install and signed GRUB name it. A
# signed grubx64.efi reads its configuration from one fixed directory, so under
# Secure Boot another name leaves a GRUB prompt.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    export LAMBOOT_LIB_DIR="$REPO/lib"
    TOOL="$REPO/tools/lamboot-migrate"
    TARGET="$BATS_TEST_TMPDIR/target"
    CALLS="$BATS_TEST_TMPDIR/calls"
    mkdir -p "$TARGET/etc"
    : > "$CALLS"
}

# install_on 'ID=... ID_LIKE=...': run the GRUB install step against a target
# tree with that os-release; every command the target would run is recorded.
install_on() {
    printf '%s\n' "$@" > "$TARGET/etc/os-release"
    run bash -c '
        source "$1"
        LAMBOOT_TARGET_ROOT="$2"
        calls="$3"
        # Stands in for the packages and shim-install: they leave the ESP files.
        target_run() {
            printf "%s\n" "$*" >> "$calls"
            local d="$LAMBOOT_TARGET_ROOT/boot/efi/EFI/$GRUB_BOOTLOADER_ID" f
            case "$1 $2" in
                "dnf "*) for f in shimx64.efi grubx64.efi; do echo x > "$d/$f"; done ;;
                shim-install\ *) mkdir -p "$d"; for f in shim.efi grub.efi; do echo x > "$d/$f"; done; echo configfile > "$d/grub.cfg" ;;
                "gen_grub_cfgstub "*) echo configfile > "$d/grub.cfg" ;;
            esac
        }
        record_action() { :; }
        install_grub_by_distro /boot/efi
        printf "id=%s\n" "$GRUB_BOOTLOADER_ID"
    ' _ "$TOOL" "$TARGET" "$CALLS"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

expects() {
    [[ "$output" == *"id=$1"* ]] || { echo "$output"; cat "$CALLS"; return 1; }
    grep -q -- "-install .*--bootloader-id=$1" "$CALLS"
}
# The families whose packages decide the directory.
packaged() {
    [[ "$output" == *"id=$1"* && -d "$TARGET/boot/efi/EFI/$1" ]] || { echo "$output"; cat "$CALLS"; return 1; }
}

@test "Debian gets EFI/debian" { install_on ID=debian; expects debian; }
@test "Ubuntu gets EFI/ubuntu" { install_on ID=ubuntu ID_LIKE=debian; expects ubuntu; }
@test "Linux Mint ships Ubuntu's signed GRUB and gets EFI/ubuntu" { install_on ID=linuxmint 'ID_LIKE="ubuntu debian"'; expects ubuntu; }
@test "Kali gets EFI/kali" { install_on ID=kali ID_LIKE=debian; expects kali; }
@test "Fedora gets EFI/fedora" { install_on ID=fedora; packaged fedora; }
@test "RHEL's directory is redhat, not its ID" {
    install_on 'ID="rhel"' 'ID_LIKE="fedora"'
    packaged redhat
    grep -q 'gen_grub_cfgstub /boot/grub2 /boot/efi/EFI/redhat' "$CALLS"
}
@test "Rocky gets EFI/rocky" { install_on 'ID="rocky"' 'ID_LIKE="rhel centos fedora"'; packaged rocky; }
@test "openSUSE Leap and Tumbleweed get EFI/opensuse" {
    install_on 'ID="opensuse-leap"' 'ID_LIKE="suse opensuse"'; packaged opensuse
    install_on 'ID="opensuse-tumbleweed"'; packaged opensuse
}
@test "SLES gets EFI/sles" { install_on 'ID="sles"' 'ID_LIKE="suse"'; packaged sles; }
@test "Arch gets EFI/arch" { install_on ID=arch; expects arch; }
@test "an Arch derivative gets its own ID" { install_on ID=manjaro ID_LIKE=arch; expects manjaro; }
