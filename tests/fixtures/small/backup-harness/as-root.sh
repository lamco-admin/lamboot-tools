#!/bin/bash
# Runs one lamboot-backup command as if root, for tests that have no root.
# Usage: as-root.sh TOOL_PATH ARGS...
#
# Only what a non-root test can't provide is replaced: the root check and the
# firmware-mode test (the machine running the tests may be UEFI or BIOS).
# Everything else is the tool's own code, run against the stubs on PATH.
# This wrapper runs a tool as if root, so the suite's power fence must be up:
# without it a tool's own reboot or unit change would reach the real machine.
if [[ "$(type -t systemctl)" != function || -z "${LBT_POWER_FENCE_DIR:-}" ]]; then
    echo "as-root.sh: the power fence is not active; run this through the bats suite (tests/support/power-fence.bash)" >&2
    exit 98
fi
tool="$1"; shift
# shellcheck source=/dev/null
source "$tool"
# BK_PLAIN_USER=1 keeps the real root check: only the firmware test is faked.
[[ -n "${BK_PLAIN_USER:-}" ]] || require_root() { :; }
_efi_booted() { [[ "${BK_FIRMWARE:-uefi}" == uefi ]]; }
# A fake loop device for the offline tests: no block device exists without root.
if [[ -n "${BK_FAKE_LOOP:-}" ]]; then
    _offline_is_block() { [[ "$1" == "$BK_FAKE_LOOP"* ]]; }
fi
# A plain file standing in for a zvol that holds a VM's variable store.
if [[ -n "${BK_FAKE_BLOCK:-}" ]]; then
    _lamboot_is_block() { [[ "$1" == "$BK_FAKE_BLOCK" ]]; }
fi
# Record every backup_before_mutation call (BK_BACKUP_CALLS names the log), then run it.
if [[ -n "${BK_BACKUP_CALLS:-}" ]]; then
    _body=$(declare -f backup_before_mutation)
    eval "${_body/backup_before_mutation/_real_backup_before_mutation}"
    backup_before_mutation() { printf '%s\n' "$*" >> "$BK_BACKUP_CALLS"; _real_backup_before_mutation "$@"; }
fi
main "$@"
