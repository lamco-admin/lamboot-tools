# shellcheck shell=bash
# Setup for the tests that run lamboot-migrate's own commands against the
# GRUB-removal engine (tests/migrate-remove-grub-*.bats). It builds on the
# engine's harness: a fixture ESP, an efibootmgr and package-manager stand-in
# that keep state in files, and the engine's seams, which are honored only
# because nothing here runs as root. The tool's main runs as "root" through
# the migrate harness's as-root.sh. Nothing touches a disk, the firmware, a
# real package manager or a systemd unit.
#
# Load with: load fixtures/small/migrate-grub-harness/helpers

# shellcheck source=/dev/null
source "$BATS_TEST_DIRNAME/fixtures/small/grub-removal-harness/helpers.bash"

MGR_TOOL="$GRT_REPO/tools/lamboot-migrate"
MGR_AS_ROOT="$GRT_REPO/tests/fixtures/small/migrate-harness/as-root.sh"

mgr_setup() {
    grt_setup
    export MIG_FIRMWARE=uefi MIG_ESP="$ESP"
    export LAMBOOT_ETC_ROOT="$T/sysroot"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc"
    # lamboot-install is a stand-in: LamBoot is already on the fixture ESP.
    printf '#!/bin/bash\nprintf "lamboot-install %%s\\n" "$*" >> "$STUB_LOG"\nexit "${STUB_RC_install:-0}"\n' > "$T/stubs/lamboot-install"
    chmod +x "$T/stubs/lamboot-install"
}

# mgr_run ARGS...: the tool's main, stdin from /dev/null, stderr kept apart.
mgr_run() { run --separate-stderr bash "$MGR_AS_ROOT" "$MGR_TOOL" "$@" < /dev/null; }

# mgr_run_closed ARGS...: stdin is closed inside the quoted command, which is how
# a service or a cron job runs it.
mgr_run_closed() {
    run --separate-stderr bash -c 'bash "$@" <&-' _ "$MGR_AS_ROOT" "$MGR_TOOL" "$@"
}

# mgr_run_typed TEXT ARGS...: TEXT on standard input.
mgr_run_typed() {
    local text="$1"; shift
    run --separate-stderr bash -c 'printf "%s\n" "$1" | bash "$2" "$3" "${@:4}"' _ "$text" "$MGR_AS_ROOT" "$MGR_TOOL" "$@"
}

# mgr_distro ID: the tree of one distribution: os-release, its GRUB directory on
# the ESP, its firmware entry and its packages, and no other distro's.
mgr_distro() {
    local id="$1" dir name pkg
    case "$id" in
        debian)              dir=debian;   name=debian;   pkg='grub-efi-amd64 2.12-9|grub-efi-amd64-signed 1+2.12+9|grub-efi-amd64-bin 2.12-9|grub-common 2.12-9|grub2-common 2.12-9|shim-signed 1.51' ;;
        ubuntu)              dir=ubuntu;   name=ubuntu;   pkg='grub-efi-amd64 2.12-1|grub-efi-amd64-signed 1+2.12|grub-efi-amd64-bin 2.12-1|grub-common 2.12-1|grub2-common 2.12-1|shim-signed 1.58' ;;
        fedora)              dir=fedora;   name=Fedora;   pkg='grub2-efi-x64 2.12-1|grub2-efi-x64-modules 2.12-1|grub2-common 2.12-1|shim-x64 15.8-1' ;;
        opensuse-tumbleweed) dir=opensuse; name=opensuse; pkg='grub2-x86_64-efi 2.12-1|grub2 2.12-1|shim 15.8-1' ;;
        *) return 1 ;;
    esac
    local d
    for d in debian ubuntu fedora opensuse; do rm -rf "$ESP/EFI/$d"; done
    mkdir -p "$ESP/EFI/$dir"
    printf 'shim\n' > "$ESP/EFI/$dir/shimx64.efi"; printf 'grub\n' > "$ESP/EFI/$dir/grubx64.efi"
    rm -f "$STUB_NVRAM"/entries/0003 "$STUB_NVRAM"/entries/0004
    printf '0005,0001\n' > "$STUB_NVRAM/order"
    grt_nvram_add 0003 "$name" "\\EFI\\$dir\\shimx64.efi"
    printf '0005,0003,0001\n' > "$STUB_NVRAM/order"
    printf '0003\n' > "$STUB_NVRAM/current"
    grt_os "$id"
    printf '%s\n' "${pkg//|/$'\n'}" 'efibootmgr 18' 'mokutil 0.7' > "$STUB_PKGS"
    grt_write_manifest
}

# mgr_boot_through_lamboot: the next boot, as the one-shot would see it.
mgr_boot_through_lamboot() { grt_boot_ok; }

# The calls that change the firmware or the packages (the engine's stubs mark them).
mgr_no_removal() { [[ "$(grt_mutations)" == 0 ]]; }
