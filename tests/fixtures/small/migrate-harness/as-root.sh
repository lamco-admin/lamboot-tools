#!/bin/bash
# Runs one lamboot-migrate command as if root, for tests that have no root.
# Usage: as-root.sh TOOL_PATH ARGS...
#
# Only the three things a non-root test cannot provide are replaced: the root
# check, the "is this a block device" test (the fixtures are plain files) and
# the firmware-mode test (the machine running the tests may be UEFI or BIOS).
# Everything else is the tool's own code. A test sets MIG_FIRMWARE to uefi or
# bios; the default is bios.
# This wrapper runs a tool as if root, so the suite's power fence must be up:
# without it a tool's own reboot or unit change would reach the real machine.
if [[ "$(type -t systemctl)" != function || -z "${LBT_POWER_FENCE_DIR:-}" ]]; then
    echo "as-root.sh: the power fence is not active; run this through the bats suite (tests/support/power-fence.bash)" >&2
    exit 98
fi
tool="$1"; shift
# shellcheck source=/dev/null
source "$tool"
require_root() { :; }
_can_mount_disks() { :; }
_is_block_device() { [[ -e "$1" ]]; }
_firmware_is_uefi() { [[ "${MIG_FIRMWARE:-bios}" == uefi ]]; }
_efivars_available() { [[ "${MIG_FIRMWARE:-bios}" == uefi ]]; }
# status asks the library, which looks at the real /sys/firmware/efi.
detect_boot_mode() { if _firmware_is_uefi; then printf 'uefi'; else printf 'bios'; fi; }
# MIG_ESP names the directory standing in for the mounted ESP; MIG_NO_TOOLS is a
# space-separated list of programs the tool must see as not installed.
if [[ -n "${MIG_ESP:-}" ]]; then detect_esp() { printf '%s' "$MIG_ESP"; }; fi
_have_tool() {
    case " ${MIG_NO_TOOLS:-} " in *" $1 "*) return 1 ;; esac
    command -v "$1" >/dev/null 2>&1
}
main "$@"
