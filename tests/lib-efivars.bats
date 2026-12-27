#!/usr/bin/env bats
# One reader for LamBootState and LamBootCrashCount; a bad read is an error,
# never a default of 0.

load support/helpers

GUID=4c414d42-4f4f-5400-0000-000000000001

setup() {
    lbt_isolate_env
    EV="$BATS_TEST_TMPDIR/efivars"
    mkdir -p "$EV"
    export LAMBOOT_EFIVARS_DIR="$EV"
    lbt_load_lib
}

put() { # put NAME HEXBYTES
    printf "$(printf '\\x%s' $2)" > "$EV/$1-$GUID"
}

@test "lamboot_efivar_u8 reads the byte after the 4-byte attribute word" {
    put LamBootState "07 00 00 00 02"
    [ "$(lamboot_efivar_u8 LamBootState)" = "2" ]
}

@test "lamboot_efivar_u8 fails with no output when the variable is missing" {
    run lamboot_efivar_u8 LamBootState
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "lamboot_efivar_u8 fails on a truncated variable instead of returning 0" {
    put LamBootState "07 00 00"
    run lamboot_efivar_u8 LamBootState
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "lamboot_efivar_u8 refuses a name with a slash or dot-dot" {
    run lamboot_efivar_u8 "../x"
    [ "$status" -eq 1 ]
    run lamboot_efivar_u8 "a/b"
    [ "$status" -eq 1 ]
}

@test "lamboot_boot_state names the four states and calls the rest unknown" {
    local n names=(Fresh Booting BootedOK CrashLoop)
    for n in 0 1 2 3; do
        put LamBootState "07 00 00 00 0$n"
        [ "$(lamboot_boot_state)" = "$n ${names[$n]}" ]
    done
    put LamBootState "07 00 00 00 09"
    [ "$(lamboot_boot_state)" = "9 Unknown" ]
}

@test "lamboot_boot_state fails when the state is unreadable" {
    run lamboot_boot_state
    [ "$status" -eq 1 ]
}

@test "lamboot_crash_count reads the counter and fails when absent" {
    put LamBootCrashCount "07 00 00 00 02"
    [ "$(lamboot_crash_count)" = "2" ]
    rm "$EV/LamBootCrashCount-$GUID"
    run lamboot_crash_count
    [ "$status" -eq 1 ]
}

@test "lamboot_boot_health_reset writes state BootedOK and counter 0, both with the attribute word 7" {
    put LamBootState "07 00 00 00 03"
    put LamBootCrashCount "07 00 00 00 03"
    run bash -c 'source "$1"; lamboot_boot_health_reset' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [ "$(od -An -tx1 -v "$EV/LamBootState-$GUID" | tr -d ' \n')" = "0700000002" ]
    [ "$(od -An -tx1 -v "$EV/LamBootCrashCount-$GUID" | tr -d ' \n')" = "0700000000" ]
}

@test "lamboot_boot_health_reset writes nothing under --dry-run" {
    put LamBootState "07 00 00 00 03"
    run bash -c 'source "$1"; LAMBOOT_DRY_RUN=1; lamboot_boot_health_reset' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [ "$(od -An -tx1 -v "$EV/LamBootState-$GUID" | tr -d ' \n')" = "0700000003" ]
}

@test "the Python reader gives the same answers on the same bytes" {
    local n
    for n in 0 1 2 3 9; do
        put LamBootState "07 00 00 00 0$n"
        run python3 -c '
import sys, pathlib
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import boot_state
data = pathlib.Path(sys.argv[2]).read_bytes()
print(boot_state.state_code(data), boot_state.state_name(boot_state.state_code(data)))' "$LBT_REPO/tools" "$EV/LamBootState-$GUID"
        [ "$status" -eq 0 ]
        [ "$output" = "$(lamboot_boot_state)" ]
    done
}

@test "the Python reader refuses a truncated variable" {
    run python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import boot_state
try:
    boot_state.state_code(b"\x07\x00\x00")
except ValueError:
    print("refused")' "$LBT_REPO/tools"
    [ "$output" = "refused" ]
}
