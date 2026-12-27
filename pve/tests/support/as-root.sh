#!/bin/bash
# Runs one pve tool command as if root, for tests that have no root. Usage:
# as-root.sh TOOL_PATH ARGS...
#
# Only what a non-root test can't provide is replaced: the root check, and the
# directories the tool would otherwise use under /var/lib and /etc/pve (taken
# from $PVE_TEST_STATE and $PVE_TEST_CONF). Everything else is the tool's own
# code; qm, pvesm and the other programs are the recording stubs.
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
[[ -n "${PVE_TEST_STATE:-}" ]] && STATE_DIR="$PVE_TEST_STATE"
[[ -n "${PVE_TEST_CONF:-}" ]] && PVE_CONF_DIR="$PVE_TEST_CONF"
[[ -n "${PVE_TEST_LAMCO:-}" ]] && PVE_LAMCO_STATE_DIR="$PVE_TEST_LAMCO"
[[ -n "${PVE_TEST_MSTATE:-}" ]] && MIGRATE_STATE_DIR="$PVE_TEST_MSTATE"
[[ -n "${PVE_TEST_NODE:-}" ]] && pve_node_name() { printf '%s' "$PVE_TEST_NODE"; }
[[ -n "${PVE_TEST_OVMF:-}" ]] && PVE_OVMF_DIRS="$PVE_TEST_OVMF"
[[ -n "${PVE_TEST_NO_VFV:-}" ]] && virt_fw_vars_path() { return 1; }
[[ -n "${PVE_TEST_SETUP_WRAPPER:-}" ]] && find_pve_setup() { printf '%s' "$PVE_TEST_SETUP_WRAPPER"; }
[[ -n "${PVE_TEST_BLOCK:-}" ]] && _lamboot_is_block() { [[ "$1" == "$PVE_TEST_BLOCK" ]]; }
main "$@"
