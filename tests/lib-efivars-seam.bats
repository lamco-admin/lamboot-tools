#!/usr/bin/env bats
# LAMBOOT_EFIVARS_DIR redirects where the variable readers and the health reset
# look. Like LAMBOOT_LOCK_FILE it is for a test, so a root run ignores it: an
# inherited variable must not point root's write of LamBootState at a directory.

load support/helpers

LB=4c414d42-4f4f-5400-0000-000000000001

setup() {
    lbt_isolate_env
    EV="$BATS_TEST_TMPDIR/efivars"
    mkdir -p "$EV"
    printf '\x07\x00\x00\x00\x02' > "$EV/LamBootState-$LB"
    printf '\x07\x00\x00\x00\x01\x11\x00\x00' > "$EV/LamBootVersion-$LB"
    export LAMBOOT_EFIVARS_DIR="$EV"
    lbt_load_lib
}

@test "a non-root run reads from LAMBOOT_EFIVARS_DIR" {
    [ "$(lamboot_efivar_u8 LamBootState)" = "2" ]
    [ "$(lamboot_running_version)" = "0.17.1" ]
}

@test "a root run ignores LAMBOOT_EFIVARS_DIR and reads the real efivarfs" {
    _lamboot_is_root() { return 0; }
    [ "$(_lamboot_efivars_dir)" = "/sys/firmware/efi/efivars" ]
    run lamboot_running_version
    [ "$status" -eq 1 ] || [ -r /sys/firmware/efi/efivars/LamBootVersion-$LB ]
}

@test "a root run's health reset never writes into the redirected directory" {
    _lamboot_is_root() { return 0; }
    LAMBOOT_DRY_RUN=1
    run lamboot_boot_health_reset
    [[ "$output" == *"/sys/firmware/efi/efivars/LamBootState-"* ]]
    [[ "$output" != *"$EV"* ]]
}

@test "a non-root dry run of the health reset names the redirected files" {
    LAMBOOT_DRY_RUN=1
    run lamboot_boot_health_reset
    [[ "$output" == *"$EV/LamBootState-"* ]]
}

@test "an override that isn't an absolute path is ignored" {
    LAMBOOT_EFIVARS_DIR="relative/dir"
    [ "$(_lamboot_efivars_dir)" = "/sys/firmware/efi/efivars" ]
}
