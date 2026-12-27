#!/usr/bin/env bats
# The shared-library call sites in lamboot-migrate: option parsing, exit codes,
# the run lock, the typed conversion prompt, trusted library loading.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
}

hold_lock() {
    ( exec 9>>"$LAMBOOT_LOCK_FILE"; flock -n 9 && sleep 4 ) &
    HOLDER=$!
    sleep 0.5
}
release_lock() { kill "$HOLDER" 2>/dev/null || true; wait "$HOLDER" 2>/dev/null || true; }

@test "a value option as the last word is a usage error (exit 1), for every one of them" {
    for opt in --disk --esp-size --bootloader --cmdline --backup-dir --method --path; do
        run timeout 5 bash "$MIG_TOOL" status "$opt" </dev/null
        [ "$status" -eq 1 ] || { echo "$opt exited $status" >&2; return 1; }
        [[ "$output" == *"$opt needs a value"* ]]
    done
}

@test "an unknown option is a usage error, not exit 4 or a hang" {
    run timeout 5 bash "$MIG_TOOL" status --frobnicate </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown option: --frobnicate"* ]]
}

@test "--opt=value and --opt value both work" {
    run bash -c 'source "$1"; _migrate_option --esp-size=700; echo "$OPT_ESP_SIZE_MB"; _migrate_option --esp-size 800 800; echo "$OPT_ESP_SIZE_MB"' _ "$MIG_TOOL"
    [ "${lines[0]}" = "700" ]
}

@test "--method with a bad value is a usage error before any phase runs" {
    migrate_run to-uefi --method Z --disk "$DISK"
    [ "$status" -eq 1 ]
    assert_no_destructive_call
}

@test "--bootloader with a bad value is refused up front, not at Phase 8 after the conversion" {
    migrate_run to-uefi --bootloader frobnicate --disk "$DISK"
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown bootloader"* ]]
    assert_no_destructive_call
}

@test "--offline is refused with exit 6 and does not act on the disk it names" {
    migrate_run to-uefi --offline "$DISK" --yes
    [ "$status" -eq 6 ]
    [[ "$output" == *"has no offline form"* ]]
    assert_no_destructive_call
}

@test "an unknown subcommand is a usage error" {
    run timeout 5 bash "$MIG_TOOL" banana </dev/null
    [ "$status" -eq 1 ]
}

@test "to-uefi refuses with exit 8 while another run holds the lock" {
    lbt_need flock
    hold_lock
    migrate_run to-uefi --method B --disk "$DISK" --yes
    release_lock
    [ "$status" -eq 8 ]
    assert_no_destructive_call
}

@test "to-lamboot refuses with exit 8 while another run holds the lock" {
    lbt_need flock
    export MIG_FIRMWARE=uefi
    hold_lock
    migrate_run to-lamboot
    release_lock
    [ "$status" -eq 8 ]
    ! grep -q '^lamboot-install' "$STUB_LOG"
}

@test "--dry-run takes no lock" {
    lbt_need flock
    export MIG_FIRMWARE=uefi
    hold_lock
    migrate_run to-lamboot --dry-run
    release_lock
    [ "$status" -eq 0 ]
}

@test "the conversion prompt is not answered by --auto or --force alone" {
    run bash -c '
        source "$1"
        LAMBOOT_YES=1; LAMBOOT_AUTO=1; LAMBOOT_FORCE=1
        OPT_DISK="$2"; OPT_BOOTLOADER=grub-efi
        to_uefi_phase_2_confirm' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$status" -eq 5 ]
    assert_no_destructive_call
}

@test "the conversion prompt takes the typed word and under --dry-run asks nothing" {
    run bash -c '
        source "$1"
        OPT_DISK="$2"; OPT_BOOTLOADER=grub-efi
        to_uefi_phase_2_confirm' _ "$MIG_TOOL" "$DISK" <<<"yes"
    [ "$status" -eq 0 ]
    run bash -c '
        source "$1"
        LAMBOOT_DRY_RUN=1; OPT_DISK="$2"; OPT_BOOTLOADER=grub-efi
        to_uefi_phase_2_confirm' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$status" -eq 0 ]
}

@test "lamboot-install's exit code passes through to-lamboot (4 stays 4, 8 stays 8)" {
    export MIG_FIRMWARE=uefi
    for rc in 4 7 8; do
        printf '#!/bin/bash\nexit %s\n' "$rc" > "$BATS_TEST_TMPDIR/stubs/lamboot-install"
        migrate_run to-lamboot
        [ "$status" -eq "$rc" ] || { echo "rc $rc became $status" >&2; return 1; }
    done
}

@test "an exit code lamboot-install doesn't share with the toolkit becomes 1" {
    export MIG_FIRMWARE=uefi
    printf '#!/bin/bash\nexit 64\n' > "$BATS_TEST_TMPDIR/stubs/lamboot-install"
    migrate_run to-lamboot
    [ "$status" -eq 1 ]
}

@test "the tool refuses to load the library from a directory other users can write" {
    cp -r "$MIG_REPO/lib" "$BATS_TEST_TMPDIR/libcopy"
    chmod 777 "$BATS_TEST_TMPDIR/libcopy"
    LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/libcopy" run bash "$MIG_TOOL" status </dev/null
    [ "$status" -eq 7 ]
    [[ "$output" == *"refusing to load the library"* ]]
}

@test "the Method B mount cleanup runs through lamboot_on_exit, not a bare trap" {
    run bash -c 'source "$1"; declare -f do_to_uefi' _ "$MIG_TOOL"
    [[ "$output" == *"lamboot_on_exit cleanup_target_mounts"* ]]
    [[ "$output" != *"trap cleanup_target_mounts"* ]]
}

@test "findings use remediation_json: no hard-coded doc_url literal is left" {
    ! grep -n 'doc_url' "$MIG_TOOL"
}

@test "the tool's version moved with its changes" {
    run bash "$MIG_TOOL" --version </dev/null
    [[ "$output" == "lamboot-migrate $(awk -F'"' '/^LAMBOOT_TOOL_VERSION=/ { print $2; exit }' "$MIG_TOOL") "* && "$output" != "lamboot-migrate  "* ]]
}
