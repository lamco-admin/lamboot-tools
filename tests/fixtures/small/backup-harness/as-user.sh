#!/bin/bash
# Runs one lamboot-backup command as the plain test user, with only the
# firmware-mode test replaced (the machine running the tests may be UEFI or BIOS:
# a clean VM isn't EFI-booted). The root check is the tool's own.
# Usage: as-user.sh TOOL_PATH ARGS...
tool="$1"; shift
# shellcheck source=/dev/null
source "$tool"
_efi_booted() { [[ "${BK_FIRMWARE:-uefi}" == uefi ]]; }
main "$@"
