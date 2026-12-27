#!/usr/bin/env bats
# lamboot-migrate refuses a --disk that contradicts the method, and Method C,
# before any write (T1-19 guard).

load fixtures/small/migrate-harness/helpers

SG_HEADER='Number  Start (sector)    End (sector)  Size       Code  Name'

setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$ROOTDISK" STUB_BACKING_DISKS="$ROOTDISK"
}

# call FUNCTION ARGS...: run one function of the tool with the fixture overrides.
call() {
    run bash -c '
        source "$1"; shift
        _is_block_device() { [[ -e "$1" ]]; }
        "$@"' _ "$MIG_TOOL" "$@" </dev/null
}



@test "--method C naming the root disk is refused before anything is written" {
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        OPT_METHOD=C; OPT_ESP_DISK="$2"; OPT_DISK="$2"; OPT_ESP_SIZE_MB=64
        carrier_find_root_disk
        carrier_guard' _ "$MIG_TOOL" "$ROOTDISK" </dev/null
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}

@test "Method B refuses a --disk that is the root disk" {
    OPT_DISK="$ROOTDISK"
    run bash -c '
        source "$1"
        _is_block_device() { [[ -e "$1" ]]; }
        OPT_DISK="$2"; guard_disk_matches_method B' _ "$MIG_TOOL" "$ROOTDISK" </dev/null
    [ "$status" -eq 4 ]
    [[ "$output" == *"holds the running system"* ]]
    assert_no_destructive_call
}

@test "Method B refuses a by-id symlink that points at the root disk" {
    ln -s "$ROOTDISK" "$D/by-id-root"
    run bash -c '
        source "$1"
        OPT_DISK="$2"; guard_disk_matches_method B' _ "$MIG_TOOL" "$D/by-id-root" </dev/null
    [ "$status" -eq 4 ]
}

@test "Method B accepts a disk that isn't the root disk" {
    run bash -c '
        source "$1"
        OPT_DISK="$2"; guard_disk_matches_method B' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$status" -eq 0 ]
}

@test "Method A refuses a --disk that isn't the running system's disk" {
    run bash -c '
        source "$1"
        OPT_DISK="$2"; guard_disk_matches_method A' _ "$MIG_TOOL" "$DISK" </dev/null
    [ "$status" -eq 4 ]
    [[ "$output" == *"--method B"* ]]
}

@test "Method A accepts the disk the system runs from" {
    run bash -c '
        source "$1"
        OPT_DISK="$2"; guard_disk_matches_method A' _ "$MIG_TOOL" "$ROOTDISK" </dev/null
    [ "$status" -eq 0 ]
}

@test "when it can't be told which disk holds / the guard refuses, for either method" {
    export STUB_FINDMNT_FAIL=1
    for m in A B; do
        run bash -c '
            source "$1"
            OPT_DISK="$2"; guard_disk_matches_method "$3"' _ "$MIG_TOOL" "$DISK" "$m" </dev/null
        [ "$status" -eq 4 ]
    done
}

@test "to-uefi with --disk naming the root disk under Method B stops in Phase 1 with no destructive call" {
    export MIG_FIRMWARE=bios
    migrate_run to-uefi --method B --disk "$ROOTDISK" --yes
    [ "$status" -eq 4 ]
    assert_no_destructive_call
}
