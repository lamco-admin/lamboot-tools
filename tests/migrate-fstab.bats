#!/usr/bin/env bats
# Phase 6 rewrites fstab through a temporary file next to it, rewrites indented
# lines too, and a failed replace leaves the old file (T1-32).

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    F="$LAMBOOT_ETC_ROOT/etc/fstab"
    printf '# /etc/fstab\n/dev/sda1\t/\text4\tdefaults\t0 1\n  /dev/sda2 none swap sw 0 0\nUUID=abcd-ef /data xfs defaults 0 2\n' > "$F"
    chmod 0640 "$F"
}

phase6() {
    run bash -c '
        source "$1"
        OPT_BACKUP_DIR=""
        to_uefi_phase_6_fstab /dev/vda3' _ "$MIG_TOOL" </dev/null
}

@test "Phase 6 rewrites a device path and keeps the line's own fields" {
    export STUB_UUID=1234-ABCD
    phase6
    [ "$status" -eq 0 ]
    grep -qP '^UUID=1234-ABCD\t/\text4\tdefaults\t0 1$' "$F"
}

@test "Phase 6 rewrites an indented device path and keeps the indent" {
    export STUB_UUID=1234-ABCD
    phase6
    [ "$status" -eq 0 ]
    grep -q '^  UUID=1234-ABCD none swap sw 0 0$' "$F"
    ! grep -q '/dev/sda' "$F"
}

@test "Phase 6 appends the ESP once and leaves other lines alone" {
    run bash -c '
        source "$1"
        blkid() { case "$*" in *"/dev/vda3"*) printf "%s\n" "ESP-0001" ;; *) printf "%s\n" "1234-ABCD" ;; esac; }
        to_uefi_phase_6_fstab /dev/vda3' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]
    grep -q '^UUID=ESP-0001 /boot/efi vfat ' "$F"
    [ "$(grep -c ' /boot/efi vfat ' "$F")" -eq 1 ]
    grep -q '^UUID=abcd-ef /data xfs defaults 0 2$' "$F"
    grep -q '^# /etc/fstab$' "$F"
}

@test "Phase 6 keeps fstab's mode and leaves no temporary file next to it" {
    export STUB_UUID=1234-ABCD
    phase6
    [ "$(stat -c %a "$F")" = "640" ]
    [ -z "$(ls "$LAMBOOT_ETC_ROOT/etc" | grep -F lamboot-new || true)" ]
}

@test "Phase 6 leaves a line alone when blkid can't read its device" {
    export STUB_BLKID_FAIL=1
    run bash -c '
        source "$1"
        blkid() { case "$*" in *"/dev/sda"*) return 2 ;; *) printf "%s\n" "1234-ABCD" ;; esac; }
        to_uefi_phase_6_fstab /dev/vda3' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]
    grep -q '^/dev/sda1' "$F"
    [[ "$output" == *"no UUID readable for /dev/sda1"* ]]
}

@test "a failed replace leaves the old file and no temporary file" {
    before=$(cat "$F")
    run bash -c 'source "$1"; replace_file_atomically "$2/nonexistent" "$3"' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR" "$F" </dev/null
    [ "$status" -ne 0 ]
    [ "$(cat "$F")" = "$before" ]
    [ -z "$(ls "$LAMBOOT_ETC_ROOT/etc" | grep -F lamboot-new || true)" ]
}

@test "Phase 6 under --dry-run changes nothing" {
    before=$(cat "$F")
    run bash -c '
        source "$1"
        LAMBOOT_DRY_RUN=1
        to_uefi_phase_6_fstab /dev/vda3' _ "$MIG_TOOL" </dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$F")" = "$before" ]
}
