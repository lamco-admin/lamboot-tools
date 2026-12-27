#!/bin/bash
# Runs one lamboot-repair or lamboot-esp command as if root, for tests that have
# no root. Usage: as-root.sh TOOL_PATH ARGS...
#
# Only what a non-root test cannot provide is replaced: the root check, the
# firmware-mode test, and (for repair) which directory stands in for the mounted
# ESP. Everything else is the tool's own code, and every program that changes a
# mount or a disk is a recording stub (helpers.bash).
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
# RH_FAKE_BLOCK names a plain file that stands in for a block device (the library's seam).
if [[ -n "${RH_FAKE_BLOCK:-}" ]]; then _lamboot_is_block() { [[ "$1" == "$RH_FAKE_BLOCK" ]]; }; fi
_firmware_is_uefi() { [[ "${RH_FIRMWARE:-uefi}" == uefi ]]; }
_efivars_available() { [[ "${RH_EFIVARFS:-present}" == present ]]; }
[[ -n "${RH_ESP:-}" ]] && ESP_DEFAULT_MOUNT="$RH_ESP"
if [[ -n "${RH_ESP:-}" ]]; then detect_esp() { [[ -n "${RH_ESP_UNMOUNTED:-}" ]] && return 1; printf '%s' "$RH_ESP"; }; fi
# RH_OFFLINE_ROOT and RH_OFFLINE_ESP stand in for what offline_setup mounts.
if [[ -n "${RH_OFFLINE_ESP:-}" ]]; then
    LAMBOOT_OFFLINE_ACTIVE=1
    LAMBOOT_OFFLINE_ESP="$RH_OFFLINE_ESP"
    LAMBOOT_OFFLINE_ROOT="${RH_OFFLINE_ROOT:-}"
    LAMBOOT_OFFLINE_LOOP_DEV=/dev/stub-loop
fi
main "$@"
