#!/usr/bin/env bats
# How lamboot-repair and lamboot-esp attach an offline image (T1-28). A check,
# a listing, a preview and a clean without --apply only read the image, so they
# attach it read-only (inspect, which the library lets through --dry-run). A
# deploy, a clean --apply and a repair write the ESP, so they ask for it
# read-write (rw-esp). The tests replace offline_setup with a function that says
# what it was called with, so nothing is attached or mounted.

load fixtures/small/repair-harness/helpers

mode_of() {
    local tool="$1"; shift
    run --separate-stderr env LAMBOOT_LIB_DIR="$RH_REPO/lib" bash -c '
        source "$1"; shift
        offline_target_check() { :; }
        offline_setup() { printf "offline_setup %s|%s\n" "$1" "${2:-ro}"; exit 0; }
        parse_args "$@"' _ "$tool" "$@"
}

@test "repair: a real run asks for the ESP read-write, a preview and a plan-only run read-only" {
    mode_of "$RH_REPAIR" --offline /dev/x --auto
    [ "$output" = "offline_setup /dev/x|rw-esp" ]
    mode_of "$RH_REPAIR" --offline /dev/x --dry-run
    [ "$output" = "offline_setup /dev/x|inspect" ]
    mode_of "$RH_REPAIR" --offline /dev/x --plan-only
    [ "$output" = "offline_setup /dev/x|inspect" ]
    mode_of "$RH_REPAIR" preview --offline /dev/x
    [ "$output" = "offline_setup /dev/x|inspect" ]
}

@test "esp: check, status, inventory, list and a clean preview read the image read-only" {
    for sub in check status inventory list; do
        mode_of "$RH_ESPTOOL" "$sub" --offline /dev/x
        [ "$output" = "offline_setup /dev/x|inspect" ] || { echo "$sub: $output" >&2; return 1; }
    done
    mode_of "$RH_ESPTOOL" clean --offline /dev/x
    [ "$output" = "offline_setup /dev/x|inspect" ]
}

@test "esp: deploy and clean --apply ask for the ESP read-write, and --dry-run turns either into a read-only attach" {
    mode_of "$RH_ESPTOOL" deploy --src /x --offline /dev/x
    [ "$output" = "offline_setup /dev/x|rw-esp" ]
    mode_of "$RH_ESPTOOL" clean --apply --offline /dev/x
    [ "$output" = "offline_setup /dev/x|rw-esp" ]
    mode_of "$RH_ESPTOOL" deploy --src /x --offline /dev/x --dry-run
    [ "$output" = "offline_setup /dev/x|inspect" ]
    mode_of "$RH_ESPTOOL" clean --apply --offline /dev/x --dry-run
    [ "$output" = "offline_setup /dev/x|inspect" ]
}

@test "both tools check the offline target before they attach anything" {
    for tool in "$RH_REPAIR" "$RH_ESPTOOL"; do
        run --separate-stderr env LAMBOOT_LIB_DIR="$RH_REPO/lib" bash -c '
            source "$1"; shift
            offline_target_check() { echo "checked $1"; }
            offline_setup() { echo attached; exit 0; }
            parse_args "$@"' _ "$tool" --offline /dev/x
        [ "$(printf '%s\n' "$output" | head -n1)" = "checked /dev/x" ]
    done
}
