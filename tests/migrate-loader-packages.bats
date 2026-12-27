#!/usr/bin/env bats
# GRUB for UEFI is installed the distribution's own way, and what that needs is
# proven before the first write.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    printf 'ID=fedora\nVERSION_ID=45\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    ESP="$LAMBOOT_ETC_ROOT/boot/efi/EFI/fedora"
    for name in rpm dnf grub2-mkconfig gen_grub_cfgstub grub2-install shim-install zypper; do tool "$name" 'exit 0'; done
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

tool() {
    printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$STUB_LOG"\n%s\n' "$1" "$2" > "$BATS_TEST_TMPDIR/stubs/$1"
    chmod +x "$BATS_TEST_TMPDIR/stubs/$1"
}
step() { run bash -c 'source "$1"; "$2" /boot/efi' _ "$MIG_TOOL" "$1" </dev/null; }
ran() { grep -q -- "^$1" "$STUB_LOG" || { cat "$STUB_LOG" >&2; echo "$output" >&2; return 1; }; }
package_files() { tool dnf 'for f in shimx64.efi grubx64.efi; do echo x > "$LAMBOOT_ETC_ROOT/boot/efi/EFI/fedora/$f"; done'; }

@test "Fedora: the packages are installed again, the stub is generated, grub2-install is never called" {
    package_files
    tool gen_grub_cfgstub 'echo configfile > "$LAMBOOT_ETC_ROOT/$2/grub.cfg"'
    step install_grub_dnf
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ran 'dnf reinstall -y --cacheonly --setopt=keepcache=1 grub2-efi-x64 shim-x64'
    ran 'gen_grub_cfgstub /boot/grub2 /boot/efi/EFI/fedora'
    ran 'grub2-mkconfig -o /boot/grub2/grub.cfg'
    ! grep -qE '^grub2-install|grub2-mkconfig -o /boot/efi' "$STUB_LOG"
}

@test "Fedora: a stub the packages wrote is left alone" {
    package_files
    mkdir -p "$ESP"; echo 'configfile $prefix/grub.cfg' > "$ESP/grub.cfg"
    step install_grub_dnf
    [ "$status" -eq 0 ]
    ! grep -q '^gen_grub_cfgstub' "$STUB_LOG"
}

@test "Fedora: packages that leave no shim end the run" {
    step install_grub_dnf
    [ "$status" -ne 0 ]
    [[ "$output" == *"no shimx64.efi"* ]]
}

@test "openSUSE: shim-install does the ESP, without NVRAM" {
    printf 'ID=opensuse-leap\nVERSION_ID=16.0\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    tool shim-install 'd="$LAMBOOT_ETC_ROOT/boot/efi/EFI/opensuse"; mkdir -p "$d"; for f in shim.efi grub.efi grub.cfg; do echo x > "$d/$f"; done'
    step install_grub_zypper
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ran 'shim-install --efi-directory=/boot/efi --config-file=/boot/grub2/grub.cfg --no-nvram'
    ran 'grub2-mkconfig -o /boot/grub2/grub.cfg'
}

@test "the entry starts openSUSE's shim.efi, not the unsigned grubx64.efi beside it" {
    esp="$LAMBOOT_ETC_ROOT/boot/efi"
    mkdir -p "$esp/EFI/opensuse"
    : > "$esp/EFI/opensuse/shim.efi"; : > "$esp/EFI/opensuse/grub.efi"; : > "$esp/EFI/opensuse/grubx64.efi"
    run bash -c 'source "$1"; installed_grub_loader "$2" opensuse' _ "$MIG_TOOL" "$esp"
    [ "$output" = '\EFI\opensuse\shim.efi' ]
}

@test "packages that no repository offers are refused at preflight" {
    tool rpm 'exit 1'; tool dnf 'exit 1'
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    [ "$status" -eq 4 ]
    [[ "$output" == *"neither installed nor offered"* ]]
    mc_assert_nothing_written
}

@test "a Fedora too old to have been examined is refused at preflight" {
    printf 'ID=fedora\nVERSION_ID=33\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    [[ "$output" == *"Fedora 40 or later"* ]]
}

@test "a fetch that fails stops the run with the disk untouched" {
    tool dnf '[[ " $* " != *" --downloadonly "* ]] || exit 1'
    lg_keep_disk
    lg_run --yes
    [ "$status" -eq 4 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"couldn't fetch"* ]]
    lg_disk_is_as_before
    ! grep -qE '^sgdisk --mbrtogpt' "$STUB_LOG"
}

@test "preflight fetches nothing" {
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    ! grep -q downloadonly "$STUB_LOG"
}

# Nothing installed: rpm -q fails, dnf offers the packages.
not_installed() { tool rpm '[[ "$1" != -q ]] || exit 1'; }

@test "preflight has dnf resolve the transaction, and installs nothing" {
    not_installed
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    ran 'dnf install -y --setopt=tsflags=test grub2-efi-x64 shim-x64'
    ! grep -qE '^dnf install -y --setopt=keepcache|^dnf .*--downloadonly' "$STUB_LOG"
}

@test "a transaction dnf can't carry out is refused at preflight" {
    not_installed
    tool dnf '[[ " $* " != *" --setopt=tsflags=test "* ]] || exit 1'
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    [ "$status" -eq 4 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"package transaction"* ]]
    mc_assert_nothing_written
}

@test "Fedora: the packages are installed and cached before the first write" {
    not_installed
    lg_run --yes
    put=$(grep -n -m1 '^dnf install -y --setopt=keepcache=1 grub2-efi-x64 shim-x64' "$STUB_LOG" | cut -d: -f1)
    kept=$(grep -n -m1 '^dnf reinstall -y --setopt=keepcache=1 --downloadonly grub2-efi-x64 shim-x64' "$STUB_LOG" | cut -d: -f1)
    write=$(grep -n -m1 '^sgdisk --mbrtogpt' "$STUB_LOG" | cut -d: -f1)
    [ -n "$put" ] && [ -n "$kept" ] && [ -n "$write" ] && [ "$put" -lt "$write" ] && [ "$kept" -lt "$write" ] \
        || { cat "$STUB_LOG" >&2; echo "$output" >&2; return 1; }
}

@test "openSUSE: the packages are installed before the first write" {
    printf 'ID=opensuse-leap\nVERSION_ID=16.0\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    not_installed
    lg_run --yes
    put=$(grep -n -m1 '^zypper -n install grub2-x86_64-efi shim' "$STUB_LOG" | cut -d: -f1)
    write=$(grep -n -m1 '^sgdisk --mbrtogpt' "$STUB_LOG" | cut -d: -f1)
    [ -n "$put" ] && [ -n "$write" ] && [ "$put" -lt "$write" ] || { cat "$STUB_LOG" >&2; echo "$output" >&2; return 1; }
}

@test "Fedora: the reinstall asks the network only when the cache can't serve" {
    package_files
    tool dnf '[[ " $* " != *" --cacheonly "* ]] || exit 1; for f in shimx64.efi grubx64.efi; do echo x > "$LAMBOOT_ETC_ROOT/boot/efi/EFI/fedora/$f"; done'
    tool gen_grub_cfgstub 'echo configfile > "$LAMBOOT_ETC_ROOT/$2/grub.cfg"'
    step install_grub_dnf
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ran 'dnf reinstall -y grub2-efi-x64 shim-x64'
}
