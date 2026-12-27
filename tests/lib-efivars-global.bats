#!/usr/bin/env bats
# lamboot_efivar_u8 under another GUID (the UEFI global namespace holds
# SecureBoot and SetupMode), the packed LamBootVersion, and the one crash-loop
# threshold reader.

load support/helpers

LB=4c414d42-4f4f-5400-0000-000000000001
GLOBAL=8be4df61-93ca-11d2-aa0d-00e098032b8c

setup() {
    lbt_isolate_env
    EV="$BATS_TEST_TMPDIR/efivars"
    mkdir -p "$EV"
    export LAMBOOT_EFIVARS_DIR="$EV"
    lbt_load_lib
}

put() { # put NAME GUID HEXBYTES
    printf "$(printf '\\x%s' $3)" > "$EV/$1-$2"
}

@test "lamboot_efivar_u8 with a second argument reads a variable under that GUID" {
    put SecureBoot $GLOBAL "06 00 00 00 01"
    [ "$(lamboot_efivar_u8 SecureBoot $GLOBAL)" = "1" ]
}

@test "the one argument form still reads LamBoot's own GUID, and not another vendor's" {
    put LamBootState $LB "07 00 00 00 02"
    put LamBootState $GLOBAL "07 00 00 00 09"
    [ "$(lamboot_efivar_u8 LamBootState)" = "2" ]
}

@test "a GUID of the wrong shape, in any case, is refused with no output" {
    put SecureBoot $GLOBAL "06 00 00 00 01"
    local g
    for g in "" "nope" "$GLOBAL/../x" "${GLOBAL}0" "8be4df61-93ca-11d2-aa0d-00e098032b8"; do
        run lamboot_efivar_u8 SecureBoot "$g"
        [ "$status" -eq 1 ] || { echo "accepted [$g]" >&2; return 1; }
        [ -z "$output" ]
    done
}

@test "an upper-case GUID finds the file efivarfs names in lower case" {
    put SecureBoot $GLOBAL "06 00 00 00 01"
    [ "$(lamboot_efivar_u8 SecureBoot "${GLOBAL^^}")" = "1" ]
}

@test "lamboot_efivar_global_u8 reads SetupMode and SecureBoot, and an unreadable one is an error, not 0" {
    put SetupMode $GLOBAL "06 00 00 00 00"
    [ "$(lamboot_efivar_global_u8 SetupMode)" = "0" ]
    run lamboot_efivar_global_u8 SecureBoot
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    put SecureBoot $GLOBAL "06 00"
    run lamboot_efivar_global_u8 SecureBoot
    [ "$status" -eq 1 ]
}

@test "lamboot_running_version unpacks the little-endian u32 (major << 16 | minor << 8 | patch)" {
    put LamBootVersion $LB "07 00 00 00 01 11 00 00"
    [ "$(lamboot_running_version)" = "0.17.1" ]
    put LamBootVersion $LB "07 00 00 00 03 02 01 00"
    [ "$(lamboot_running_version)" = "1.2.3" ]
    put LamBootVersion $LB "07 00 00 00 00 00 00 01"
    [ "$(lamboot_running_version)" = "256.0.0" ]
}

@test "lamboot_running_version fails with no output when the variable is missing or short" {
    run lamboot_running_version
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    put LamBootVersion $LB "07 00 00 00 01 11"
    run lamboot_running_version
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

# ── lamboot_crash_threshold ───────────────────────────────────────────────

esp_with_policy() { # esp_with_policy TEXT
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/LamBoot"
    printf '%s\n' "$1" > "$ESP/EFI/LamBoot/policy.toml"
}

@test "lamboot_crash_threshold reads crash_threshold from policy.toml on the ESP" {
    esp_with_policy 'crash_threshold = 5'
    [ "$(lamboot_crash_threshold "$ESP")" = "5" ]
}

@test "the default is 3 when there is no policy, no key, an empty ESP argument or junk" {
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP"
    [ "$(lamboot_crash_threshold "$ESP")" = "3" ]
    esp_with_policy 'timeout = 5'
    [ "$(lamboot_crash_threshold "$ESP")" = "3" ]
    esp_with_policy 'crash_threshold = many'
    [ "$(lamboot_crash_threshold "$ESP")" = "3" ]
    [ "$(lamboot_crash_threshold "")" = "3" ]
    [ "$(lamboot_crash_threshold "$BATS_TEST_TMPDIR/none")" = "3" ]
}

@test "a threshold above 10 is capped at 10 and 0 means the default" {
    esp_with_policy 'crash_threshold = 99'
    [ "$(lamboot_crash_threshold "$ESP")" = "10" ]
    esp_with_policy 'crash_threshold = 0'
    [ "$(lamboot_crash_threshold "$ESP")" = "3" ]
}

@test "a quoted value and spaces around the equals sign are read the way core reads them" {
    esp_with_policy '  crash_threshold   =   "4"  '
    [ "$(lamboot_crash_threshold "$ESP")" = "4" ]
}

@test "the first crash_threshold line wins and a commented one doesn't count" {
    esp_with_policy $'# crash_threshold = 9\ncrash_threshold = 2\ncrash_threshold = 7'
    [ "$(lamboot_crash_threshold "$ESP")" = "2" ]
}
