#!/usr/bin/env bats
# What the tools asked of the backup store: a public backup_root_dir, a tool
# name that can't start with "lamboot-", and backup_before_mutation on a path
# with a newline in its name (refused, naming the file), a backslash in it, or
# a read-only directory above it.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/var-backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
    SRC="$BATS_TEST_TMPDIR/etc"
    mkdir -p "$SRC"
}

teardown() {
    chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true
}

@test "backup_root_dir prints the directory run directories live in" {
    [ "$(backup_root_dir)" = "$LAMBOOT_BACKUP_ROOT" ]
}

@test "backup_root_dir with --backup-dir prints that directory, without a trailing slash" {
    mkdir -m 0700 "$BATS_TEST_TMPDIR/custom"
    LAMBOOT_BACKUP_DIR_OPT="$BATS_TEST_TMPDIR/custom/"
    [ "$(backup_root_dir)" = "$BATS_TEST_TMPDIR/custom" ]
}

@test "backup_root_dir fails with no output for an unusable --backup-dir" {
    LAMBOOT_BACKUP_DIR_OPT="relative/dir"
    run backup_root_dir
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "backup_root_dir agrees with the directory backup_dir_new makes" {
    d=$(backup_dir_new repair)
    [ "$(dirname "$d")" = "$(backup_root_dir)" ]
}

@test "backup_dir_new rejects a tool name that starts with lamboot-" {
    run backup_dir_new lamboot-backup
    [ "$status" -eq 1 ]
    [[ "$output" == *"lamboot-"* ]]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "backup_before_mutation rejects it too, as a usage error" {
    run bash -c 'source "$1"; backup_before_mutation lamboot-backup "$2"' _ "$LBT_LIB" "$SRC"
    [ "$status" -eq 1 ]
    [[ "$output" == *"bad tool name"* ]]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a tool name that merely contains lamboot is still fine" {
    backup_dir_new my-lamboot-tool >/dev/null
    backup_dir_new lambootfs >/dev/null
}

@test "a path with a newline in its name is refused with exit 4, naming the file, and no directory is left" {
    printf 'odd\n' > "$SRC/a"$'\n'"b.conf"
    run --separate-stderr bash -c 'source "$1"; backup_before_mutation repair "$2/a"$'"'"'\n'"'"'"b.conf"' _ "$LBT_LIB" "$SRC"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"a?b.conf"* && "$stderr" == *"newline"* ]]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a newline name inside a tree is refused the same way" {
    mkdir -p "$SRC/tree"
    printf 'ok\n' > "$SRC/tree/fine"
    printf 'odd\n' > "$SRC/tree/x"$'\n'"y"
    run --separate-stderr bash -c 'source "$1"; backup_before_mutation repair "$2/tree"' _ "$LBT_LIB" "$SRC"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"x?y"* ]]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a path with a backslash in its name is backed up and verifies" {
    printf 'bs\n' > "$SRC/a\\b.conf"
    backup_before_mutation repair "$SRC/a\\b.conf" 2>/dev/null
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
}

@test "the manifest names a backslash file as valid JSON" {
    lbt_require_jq
    printf 'bs\n' > "$SRC/a\\b.conf"
    backup_before_mutation repair "$SRC/a\\b.conf" 2>/dev/null
    jq -e --arg p "$SRC/a\\b.conf" '.files[0].path == $p' "$LAMBOOT_BACKUP_REF/MANIFEST.json" >/dev/null
}

@test "a tampered copy of a backslash file is caught by backup_dir_verify" {
    printf 'bs\n' > "$SRC/a\\b.conf"
    backup_before_mutation repair "$SRC/a\\b.conf" 2>/dev/null
    printf 'changed\n' > "$LAMBOOT_BACKUP_REF/files$SRC/a\\b.conf"
    run backup_dir_verify "$LAMBOOT_BACKUP_REF"
    [ "$status" -ne 0 ]
}

@test "a read-only directory is backed up with its files and keeps its mode" {
    mkdir -p "$SRC/ro/deep"
    printf 'one\n' > "$SRC/ro/one"
    printf 'two\n' > "$SRC/ro/deep/two"
    chmod 0555 "$SRC/ro/deep" "$SRC/ro"
    backup_before_mutation repair "$SRC/ro" 2>/dev/null
    [ "$(cat "$LAMBOOT_BACKUP_REF/files$SRC/ro/deep/two")" = "two" ]
    [ "$(stat -c %a "$LAMBOOT_BACKUP_REF/files$SRC/ro")" = "555" ]
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
}

@test "two files under one read-only parent are both backed up, and the parent keeps its mode" {
    mkdir -p "$SRC/ro"
    printf 'one\n' > "$SRC/ro/one"
    printf 'two\n' > "$SRC/ro/two"
    chmod 0555 "$SRC/ro"
    backup_before_mutation repair "$SRC/ro/one" "$SRC/ro/two" 2>/dev/null
    [ "$(cat "$LAMBOOT_BACKUP_REF/files$SRC/ro/two")" = "two" ]
    [ "$(stat -c %a "$LAMBOOT_BACKUP_REF/files$SRC/ro")" = "555" ]
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
}

@test "a failure under a read-only parent still removes the half-made directory" {
    [ "$(id -u)" -ne 0 ] || skip "root reads everything"
    mkdir -p "$SRC/ro"
    printf 'one\n' > "$SRC/ro/one"
    printf 'two\n' > "$SRC/ro/two"
    chmod 0000 "$SRC/ro/two"
    chmod 0555 "$SRC/ro"
    run bash -c 'source "$1"; backup_before_mutation repair "$2/ro/one" "$2/ro/two"' _ "$LBT_LIB" "$SRC"
    [ "$status" -eq 4 ]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "an empty directory in a tree is kept" {
    mkdir -p "$SRC/tree/empty"
    printf 'x\n' > "$SRC/tree/f"
    backup_before_mutation repair "$SRC/tree" 2>/dev/null
    [ -d "$LAMBOOT_BACKUP_REF/files$SRC/tree/empty" ]
}

@test "a symlink inside a tree stays a symlink in the copy" {
    mkdir -p "$SRC/tree"
    printf 'x\n' > "$SRC/tree/f"
    ln -s f "$SRC/tree/l"
    backup_before_mutation repair "$SRC/tree" 2>/dev/null
    [ -L "$LAMBOOT_BACKUP_REF/files$SRC/tree/l" ]
    [ "$(readlink "$LAMBOOT_BACKUP_REF/files$SRC/tree/l")" = f ]
}

@test "a refusal names the file that couldn't be read" {
    printf 'secret\n' > "$SRC/locked"
    chmod 0000 "$SRC/locked"
    [ "$(id -u)" -ne 0 ] || skip "root reads everything"
    run --separate-stderr bash -c 'source "$1"; backup_before_mutation repair "$2/locked"' _ "$LBT_LIB" "$SRC"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"locked"* ]]
    [ -z "$(ls "$LAMBOOT_BACKUP_ROOT")" ]
}
