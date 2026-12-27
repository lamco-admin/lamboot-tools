#!/usr/bin/env bats
# lamboot-migrate guardrail unit tests — spec SDS-7 §5
#
# Tests the individual guard_* functions for expected refusal behavior
# without actually invoking the full to-uefi pipeline.

setup() {
    TOOL="$BATS_TEST_DIRNAME/../tools/lamboot-migrate"
    LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    export LAMBOOT_LIB_DIR="$LIB_DIR"

    LIB="$LIB_DIR/lamboot-toolkit-lib.sh"
    HELP_LIB="$LIB_DIR/lamboot-toolkit-help.sh"
    [ -f "$LIB" ] || skip "shared library not found"
    # shellcheck source=../lib/lamboot-toolkit-lib.sh
    source "$LIB"
    # shellcheck source=../lib/lamboot-toolkit-help.sh
    source "$HELP_LIB"

    LAMBOOT_TOOL_NAME="lamboot-migrate"
    LAMBOOT_TOOL_VERSION="1.0.0-dev"
}

@test "detect_target_disk returns the disk under / on a Linux host" {
    root=$(findmnt -n -o SOURCE --target / | head -n 1)
    want=$(lsblk -snlpo NAME,TYPE -- "${root%%\[*}" 2>/dev/null | awk '$2 == "disk" {print $1}') || want=""
    [[ "$want" == /dev/* && "$want" != *$'\n'* ]] || skip "/ is not on one disk here"
    # The whole tool: the function reads the mounts through the library.
    run bash -c 'source "$1"; OPT_DISK=""; detect_target_disk' _ "$TOOL"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$output" = "$want" ]
}

@test "detect_proxmox_method returns A B C or auto-selected single char" {
    eval "$(sed -n '/^detect_proxmox_method()/,/^}/p' "$TOOL")"
    OPT_METHOD="A"
    result=$(detect_proxmox_method)
    [ "$result" = "A" ]

    OPT_METHOD="b"
    result=$(detect_proxmox_method)
    [ "$result" = "B" ]

    OPT_METHOD="auto"
    result=$(detect_proxmox_method)
    [[ "$result" == "A" || "$result" == "B" || "$result" == "C" ]]
}

@test "detect_proxmox_method rejects invalid --method value" {
    eval "$(sed -n '/^detect_proxmox_method()/,/^}/p' "$TOOL")"
    OPT_METHOD="Z"
    run detect_proxmox_method
    [ "$status" -ne 0 ]
    [[ "$output" == *"invalid --method"* ]] || [[ "$output" == *"invalid"* ]]
}

@test "guard_method_prerequisites Method B refuses without --disk" {
    # Source the whole tool (via BASH_SOURCE guard) so we get all the
    # helper functions guard_method_prerequisites depends on.
    run bash -c "
        set -uo pipefail
        export LAMBOOT_LIB_DIR='$LIB_DIR'
        source '$TOOL'
        OPT_METHOD='B'
        OPT_DISK=''
        guard_method_prerequisites
    "
    # Method B + no --disk → EXIT_UNSAFE (4)
    [ "$status" -eq 4 ]
    [[ "$output" == *"Method B"* ]] || [[ "$output" == *"method"* ]]
}

@test "guard_method_prerequisites has no interim refusal of Method C: the carrier rules are their own steps" {
    run bash -c "
        set -uo pipefail
        export LAMBOOT_LIB_DIR='$LIB_DIR'
        source '$TOOL'
        OPT_METHOD='C'
        OPT_DISK='/dev/vda'   # pretend target
        guard_method_prerequisites
    "
    [ "$status" -eq 0 ]
}
