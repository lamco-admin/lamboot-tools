#!/usr/bin/env bats
# backup_latest TOOL names TOOL's own newest backup, not one of a tool whose
# name starts with TOOL- (a repair rollback's backup is not a repair run's).

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -m 0700 "$LAMBOOT_BACKUP_ROOT"
    RUN="$LAMBOOT_BACKUP_ROOT/lamboot-repair-2026-12-25T01-00-00-aaaaaa"
    BACK="$LAMBOOT_BACKUP_ROOT/lamboot-repair-rollback-2026-12-25T02-00-00-bbbbbb"
    mkdir -m 0700 "$RUN" "$BACK"
    touch -d '2026-12-25 01:00' "$RUN"
    touch -d '2026-12-25 02:00' "$BACK"
}

@test "backup_latest repair skips a newer repair-rollback backup" {
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; backup_latest repair' _ "$REPO"
    [ "$status" -eq 0 ]
    [ "$output" = "$RUN" ]
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; backup_latest repair-rollback' _ "$REPO"
    [ "$output" = "$BACK" ]
}
