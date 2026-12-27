#!/usr/bin/env bats
# A command of the conversion that fails ends the run, with its own output, and
# the step can be done again with --stage.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64.efi" dist
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# failing NAME: NAME is installed, says why and fails.
failing() {
    printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$STUB_LOG"\necho "%s: the reason it gave" >&2\nexit 3\n' "$1" "$1" \
        > "$BATS_TEST_TMPDIR/stubs/$1"
    chmod +x "$BATS_TEST_TMPDIR/stubs/$1"
}

installer() { run bash -c 'source "$1"; "$2" /boot/efi' _ "$MIG_TOOL" "$1" </dev/null; }

refused_with() {
    [ "$status" -ne 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"$1: the reason it gave"* && "$output" == *"$1 failed"* ]] || { echo "$output" >&2; return 1; }
}

@test "a failing update-grub ends the apt install" { failing update-grub; installer install_grub_apt; refused_with update-grub; }
# as_family ID COMMAND: the install step as on that distribution.
as_family() { run bash -c 'source "$1"; ID_UNDER_TEST="$3"; grub_bootloader_id() { printf "%s" "$ID_UNDER_TEST"; }; "$2" /boot/efi' _ "$MIG_TOOL" "$2" "$1" </dev/null; }

# The ESP files the distribution's packages and shim-install would leave.
esp_files() {
    local d="$LAMBOOT_ETC_ROOT/boot/efi/EFI/$1"; shift
    mkdir -p "$d"
    for f in "$@"; do echo configfile > "$d/$f"; done
}

@test "a failing grub2-mkconfig ends the dnf install" {
    esp_files fedora shimx64.efi grubx64.efi grub.cfg
    failing grub2-mkconfig; as_family fedora install_grub_dnf; refused_with grub2-mkconfig
}
@test "a failing grub-mkconfig ends the pacman install" { failing grub-mkconfig; installer install_grub_pacman; refused_with grub-mkconfig; }
@test "a failing shim-install ends the zypper install" {
    failing shim-install; as_family opensuse install_grub_zypper; refused_with shim-install
}

@test "a failing update-grub in the target's chroot ends the run too" {
    failing update-grub
    root="$BATS_TEST_TMPDIR/target"
    mkdir -p "$root/usr/sbin"
    : > "$root/usr/sbin/update-grub"; chmod +x "$root/usr/sbin/update-grub"
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT="$2"; install_grub_apt /boot/efi' _ "$MIG_TOOL" "$root" </dev/null
    refused_with update-grub
}

@test "after a failed update-grub the run can be resumed at bootloader and rolled back" {
    failing update-grub
    lg_run --yes
    [ "$status" -eq 1 ]
    dir=$(lg_backup_dir)
    [ -e "$dir/phase-7.done" ] && [ ! -e "$dir/phase-8.done" ]
    printf '#!/bin/bash\nexit 0\n' > "$BATS_TEST_TMPDIR/stubs/update-grub"
    export STUB_PTTYPE_vda=gpt
    run bash -c 'bash "$1" "$2" to-uefi --stage bootloader --backup-dir "$3" --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "a copy to the fallback path that fails ends the run" {
    printf '#!/bin/bash\n[[ "${*: -1}" == */BOOTX64.EFI ]] && { echo "cp: the reason it gave" >&2; exit 1; }\nexec /usr/bin/cp "$@"\n' > "$BATS_TEST_TMPDIR/stubs/cp"
    chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
    lg_run --yes
    [ "$status" -eq 1 ]
    [[ "$output" == *"cp: the reason it gave"* ]]
    [ ! -e "$(lg_backup_dir)/phase-9.done" ]
}

separate() {
    root="$BATS_TEST_TMPDIR/target"
    mkdir -p "$root/etc"
    printf 'UUID=1 / ext4 defaults 0 1\n%s %s ext4 defaults 0 2\n' "$1" "$2" > "$root/etc/fstab"
    failing mount
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT="$2"; OPT_DISK=/dev/null; mount_target_separate_filesystems; echo WENT-ON' _ "$MIG_TOOL" "$root" </dev/null
}

@test "a separate /boot that can't be mounted ends the run" {
    printf '#!/bin/bash\necho /dev/null\n' > "$BATS_TEST_TMPDIR/stubs/blkid"
    separate /dev/null /boot
    [[ "$output" != *"WENT-ON"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"/boot"* ]]
}

@test "a separate /var that can't be mounted is a warning and the run goes on" {
    separate UUID=nothing /var
    [[ "$output" == *"WENT-ON"* && "$output" == *"/var"* ]]
}
