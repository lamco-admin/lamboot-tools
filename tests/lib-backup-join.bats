#!/usr/bin/env bats
# One backup directory per run. A second backup_before_mutation call with another
# tool name, or a directory made earlier by backup_dir_new, joins the first one
# instead of making a second (the to-lamboot run and the GRUB-removal engine
# each made their own).

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/var-backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
    SRC="$BATS_TEST_TMPDIR/etc"; mkdir -p "$SRC"
    printf 'one\n' > "$SRC/one.conf"
    printf 'two\n' > "$SRC/two.conf"
}

@test "a second call with another tool name adds to the first call's directory" {
    backup_before_mutation migrate "$SRC/one.conf" 2>/dev/null
    first="$LAMBOOT_BACKUP_REF"
    backup_before_mutation grub-removal "$SRC/two.conf" 2>/dev/null
    [ "$LAMBOOT_BACKUP_REF" = "$first" ]
    [ "$(ls "$LAMBOOT_BACKUP_ROOT" | wc -l)" = "1" ]
    [ -f "$first/files$SRC/one.conf" ] && [ -f "$first/files$SRC/two.conf" ]
    backup_dir_verify "$first"
}

@test "the manifest keeps the first call's files and names both after the second" {
    lbt_require_jq
    backup_before_mutation migrate "$SRC/one.conf" 2>/dev/null
    backup_before_mutation grub-removal "$SRC/two.conf" 2>/dev/null
    jq -e '.tool == "migrate" and ([.files[].path] | sort) == ["'"$SRC"'/one.conf","'"$SRC"'/two.conf"]' "$LAMBOOT_BACKUP_REF/MANIFEST.json" >/dev/null
}

@test "backup_adopt joins a directory backup_dir_new made, even one made in a command substitution" {
    lbt_require_jq
    d=$(backup_dir_new to-lamboot)
    printf 'efi\n' > "$d/efi-vars.txt"
    backup_adopt "$d"
    [ "$LAMBOOT_BACKUP_REF" = "$d" ]
    [ "$LAMBOOT_JSON_BACKUP_DIR" = "$d" ]
    backup_before_mutation grub-removal "$SRC/one.conf" 2>/dev/null
    [ "$LAMBOOT_BACKUP_REF" = "$d" ]
    [ -f "$d/files$SRC/one.conf" ]
    [ -f "$d/efi-vars.txt" ]
    [ "$(ls "$LAMBOOT_BACKUP_ROOT" | wc -l)" = "1" ]
    jq -e '.tool == "to-lamboot"' "$d/MANIFEST.json" >/dev/null
}

@test "files the adopted directory already listed stay in SHA256SUMS and in the manifest" {
    lbt_require_jq
    d=$(backup_dir_new to-lamboot)
    backup_adopt "$d"
    backup_before_mutation to-lamboot "$SRC/one.conf" 2>/dev/null
    backup_before_mutation grub-removal "$SRC/two.conf" 2>/dev/null
    grep -q 'one.conf' "$d/SHA256SUMS" && grep -q 'two.conf' "$d/SHA256SUMS"
    jq -e '(.files | length) == 2' "$d/MANIFEST.json" >/dev/null
    backup_dir_verify "$d"
}

@test "backup_adopt refuses a directory that isn't a valid backup directory" {
    mkdir -p "$BATS_TEST_TMPDIR/plain"
    run backup_adopt "$BATS_TEST_TMPDIR/plain"
    [ "$status" -eq 1 ]
    run backup_adopt "$LAMBOOT_BACKUP_ROOT/../etc"
    [ "$status" -eq 1 ]
    run backup_adopt ""
    [ "$status" -eq 1 ]
}

@test "backup_adopt refuses a directory with loose permissions" {
    d=$(backup_dir_new migrate)
    chmod 0755 "$d"
    run backup_adopt "$d"
    [ "$status" -eq 1 ]
}

@test "a path already saved in this run keeps its first copy across tool names" {
    backup_before_mutation migrate "$SRC/one.conf" 2>/dev/null
    printf 'changed\n' > "$SRC/one.conf"
    backup_before_mutation grub-removal "$SRC/one.conf" 2>/dev/null
    [ "$(cat "$LAMBOOT_BACKUP_REF/files$SRC/one.conf")" = "one" ]
}

@test "when the joined call fails the first call's directory stays" {
    backup_before_mutation migrate "$SRC/one.conf" 2>/dev/null
    first="$LAMBOOT_BACKUP_REF"
    printf 'x\n' > "$SRC/locked"; chmod 0000 "$SRC/locked"
    [ "$(id -u)" -ne 0 ] || skip "root reads everything"
    run bash -c 'source "$1"; export LAMBOOT_BACKUP_ROOT="$2"; LAMBOOT_BACKUP_REF="$3"; backup_before_mutation grub-removal "$4/locked"' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$first" "$SRC"
    [ "$status" -eq 4 ]
    [ -d "$first" ]
    backup_dir_verify "$first"
}
