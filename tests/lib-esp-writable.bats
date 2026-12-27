#!/usr/bin/env bats
# The ESP may be mounted read-only on purpose. A writer remounts it read-write
# for its change and puts it back, only when it was the one that remounted it,
# on every exit. findmnt and mount are stubs that log; the ESP is a scratch
# directory.

load support/helpers

setup() {
    lbt_isolate_env
    LOG="$BATS_TEST_TMPDIR/host.log"; : > "$LOG"
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP"
    export LOG ESP
    lbt_stub findmnt 'echo "$STUB_OPTS"'
    lbt_stub mount 'echo "mount $*" >> "$LOG"; [ "${STUB_MOUNT_FAIL:-0}" = 1 ] && exit 1; exit 0'
    lbt_load_lib
}

@test "a read-write ESP is left alone and reported writable" {
    STUB_OPTS="rw,relatime" esp_make_writable "$ESP"
    [ ! -s "$LOG" ]
}

@test "a read-only ESP is remounted read-write, and put back by esp_restore_mount_state" {
    STUB_OPTS="ro,relatime" esp_make_writable "$ESP"
    grep -q "mount -o remount,rw $ESP" "$LOG"
    esp_restore_mount_state
    grep -q "mount -o remount,ro $ESP" "$LOG"
}

@test "restoring twice remounts once" {
    STUB_OPTS="ro" esp_make_writable "$ESP"
    esp_restore_mount_state
    esp_restore_mount_state
    [ "$(grep -c 'remount,ro' "$LOG")" = "1" ]
}

@test "an ESP the tool didn't remount is never touched by the restore" {
    STUB_OPTS="rw" esp_make_writable "$ESP"
    esp_restore_mount_state
    [ ! -s "$LOG" ]
}

@test "a failed remount returns 1 and leaves nothing to restore" {
    STUB_OPTS="ro" STUB_MOUNT_FAIL=1 run esp_make_writable "$ESP"
    [ "$status" -eq 1 ]
    : > "$LOG"
    esp_restore_mount_state
    [ ! -s "$LOG" ]
}

@test "a directory that can't be written is reported as not writable even when mounted rw" {
    [ "$(id -u)" -ne 0 ] || skip "root writes anywhere"
    chmod 0555 "$ESP"
    STUB_OPTS="rw" run esp_make_writable "$ESP"
    chmod 0755 "$ESP"
    [ "$status" -eq 1 ]
}

@test "the probe file is removed" {
    STUB_OPTS="rw" esp_make_writable "$ESP"
    [ -z "$(ls -A "$ESP")" ]
}

@test "the restore runs on exit, even when the tool dies" {
    run bash -c '
        source "$1"
        PATH="$2:$PATH"
        STUB_OPTS=ro esp_make_writable "$3"
        die "boom"' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/stubs" "$ESP"
    [ "$status" -eq 1 ]
    grep -q "remount,ro $ESP" "$LOG"
}

@test "with no argument it uses ESP_MOUNT, the variable both tools keep" {
    ESP_MOUNT="$ESP"
    STUB_OPTS="ro" esp_make_writable
    grep -q "mount -o remount,rw $ESP" "$LOG"
    esp_restore_mount_state
}

@test "with no mount at all it fails" {
    ESP_MOUNT=""
    run esp_make_writable
    [ "$status" -eq 1 ]
}

@test "an offline ESP is not remounted: it is writable only when it was attached read-write" {
    LAMBOOT_OFFLINE_ACTIVE=1
    LAMBOOT_OFFLINE_MODE=rw
    STUB_OPTS="ro" esp_make_writable "$ESP"
    [ ! -s "$LOG" ]
    chmod 0555 "$ESP"
    LAMBOOT_OFFLINE_MODE=ro
    [ "$(id -u)" -eq 0 ] || { run esp_make_writable "$ESP"; [ "$status" -eq 1 ]; }
    chmod 0755 "$ESP"
}
