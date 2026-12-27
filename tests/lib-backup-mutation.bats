#!/usr/bin/env bats
# The backup store paths (SPEC-TOOLKIT-V1 5.5) and backup_before_mutation: the
# one call a mutating tool makes before its first change.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/var-backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"
    SRC="$BATS_TEST_TMPDIR/etc"
    mkdir -p "$SRC"
    printf 'UUID=1 / ext4 defaults 0 1\n' > "$SRC/fstab"
    mkdir -p "$SRC/esp/EFI/BOOT"
    printf 'BINARY\0DATA' > "$SRC/esp/EFI/BOOT/BOOTX64.EFI"
    printf 'cfg\n' > "$SRC/esp/lamboot.conf"
}

# --- store paths -------------------------------------------------------

@test "backup_store_dir is <root>/lamboot, where label snapshots live" {
    [ "$(backup_store_dir)" = "$LAMBOOT_BACKUP_ROOT/lamboot" ]
}

@test "--backup-dir is a common flag: parse_common_flag returns 8 and lamboot_parse_args stores it" {
    run parse_common_flag --backup-dir
    [ "$status" -eq 8 ]
    run bash -c '
        source "$1"
        h() { return 0; }
        lamboot_parse_args h --backup-dir /x/y
        printf "%s" "$LAMBOOT_BACKUP_DIR_OPT"' _ "$LBT_LIB"
    [ "$output" = "/x/y" ]
}

@test "--backup-dir without a value exits 1" {
    run --separate-stderr bash -c 'source "$1"; h() { return 0; }; lamboot_parse_args h --backup-dir' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
}

@test "with --backup-dir both the label store and the run directories are inside it" {
    mkdir -p "$BATS_TEST_TMPDIR/custom"
    chmod 0700 "$BATS_TEST_TMPDIR/custom"
    LAMBOOT_BACKUP_DIR_OPT="$BATS_TEST_TMPDIR/custom"
    [ "$(backup_store_dir)" = "$BATS_TEST_TMPDIR/custom" ]
    local d
    d=$(backup_dir_new test-tool)
    [ "$(dirname "$d")" = "$BATS_TEST_TMPDIR/custom" ]
}

@test "--backup-dir must be an absolute path to an existing directory the invoker may trust" {
    LAMBOOT_BACKUP_DIR_OPT="relative/dir"
    run backup_store_dir
    [ "$status" -eq 1 ]
    LAMBOOT_BACKUP_DIR_OPT="$BATS_TEST_TMPDIR/does-not-exist"
    run backup_store_dir
    [ "$status" -eq 1 ]
    mkdir -m 0777 "$BATS_TEST_TMPDIR/open"
    chmod 0777 "$BATS_TEST_TMPDIR/open"
    LAMBOOT_BACKUP_DIR_OPT="$BATS_TEST_TMPDIR/open"
    run backup_store_dir
    [ "$status" -eq 1 ]
}

@test "backup_label_path maps a label to <store>/<label>.json" {
    [ "$(backup_label_path pre-migration)" = "$LAMBOOT_BACKUP_ROOT/lamboot/pre-migration.json" ]
    [ "$(backup_label_path 'before_repair.2026')" = "$LAMBOOT_BACKUP_ROOT/lamboot/before_repair.2026.json" ]
}

@test "backup_label_path refuses labels that could leave the store (exit 1, no output)" {
    local bad
    for bad in "" "../x" "a/b" ".hidden" "-rf" "a b" "x.json" $'a\nb' "$(printf 'x%.0s' {1..130})"; do
        run backup_label_path "$bad"
        [ "$status" -eq 1 ] || { echo "accepted [$bad]" >&2; return 1; }
        [ -z "$output" ]
    done
}

@test "backup_arg_is_path: a slash or a .json suffix means a path, anything else is a label" {
    backup_arg_is_path /tmp/x.json
    backup_arg_is_path ./x
    backup_arg_is_path name.json
    run backup_arg_is_path pre-migration
    [ "$status" -eq 1 ]
    run backup_arg_is_path ""
    [ "$status" -eq 1 ]
}

@test "backup_label_path_new refuses a label that exists (exit 4, the file untouched)" {
    mkdir -p "$LAMBOOT_BACKUP_ROOT/lamboot"
    printf 'old' > "$LAMBOOT_BACKUP_ROOT/lamboot/lbl.json"
    run backup_label_path_new lbl
    [ "$status" -eq 4 ]
    [ "$(cat "$LAMBOOT_BACKUP_ROOT/lamboot/lbl.json")" = "old" ]
    run backup_label_path_new fresh
    [ "$status" -eq 0 ]
    [ "$output" = "$LAMBOOT_BACKUP_ROOT/lamboot/fresh.json" ]
}

# --- backup_before_mutation ------------------------------------------

@test "backup_before_mutation stores the pre-image, a verified manifest and SUCCESS.flag" {
    lbt_require_jq
    backup_before_mutation test-tool "$SRC/fstab" "$SRC/esp"
    local d="$LAMBOOT_BACKUP_REF"
    [ -d "$d" ]
    [ "$(stat -c %a "$d")" = "700" ]
    backup_dir_validate "$d"
    [ -e "$d/SUCCESS.flag" ]
    cmp "$SRC/fstab" "$d/files$SRC/fstab"
    cmp "$SRC/esp/EFI/BOOT/BOOTX64.EFI" "$d/files$SRC/esp/EFI/BOOT/BOOTX64.EFI"
    jq -e --arg p "$SRC/fstab" '.tool == "test-tool" and (.files | map(.path) | index($p)) != null and (.files[0].sha256 | length) == 64' "$d/MANIFEST.json" >/dev/null
    backup_dir_verify "$d"
}

@test "backup_before_mutation sets the envelope backup_dir and the backup_ref for actions" {
    lbt_require_jq
    LAMBOOT_JSON=1
    backup_before_mutation test-tool "$SRC/fstab"
    [ "$LAMBOOT_JSON_BACKUP_DIR" = "$LAMBOOT_BACKUP_REF" ]
    record_action "fstab.edit" "$SRC/fstab" ok true '{}' "$LAMBOOT_BACKUP_REF"
    emit_json 0 | jq -e --arg d "$LAMBOOT_BACKUP_REF" '.backup_dir == $d and .actions_taken[0].backup_ref == $d' >/dev/null
}

@test "backup_before_mutation records a path that does not exist yet as absent" {
    lbt_require_jq
    backup_before_mutation test-tool "$SRC/fstab" "$SRC/not-there"
    jq -e --arg p "$SRC/not-there" '.absent == [$p]' "$LAMBOOT_BACKUP_REF/MANIFEST.json" >/dev/null
}

@test "backup_before_mutation records the real command with secrets hidden" {
    lbt_require_jq
    run --separate-stderr bash -c '
        lib="$1"; root="$2"; src="$3"
        set -- --passphrase CANARY-1 --note "a b"
        source "$lib"
        LAMBOOT_BACKUP_ROOT="$root"
        backup_before_mutation test-tool "$src"
        cat "$LAMBOOT_BACKUP_REF/MANIFEST.json"' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$SRC/fstab"
    [ "$status" -eq 0 ]
    [[ "$output" != *CANARY* ]]
    echo "$output" | jq -e '.command | contains("--passphrase ***") and contains("'"'"'a b'"'"'")' >/dev/null
}

@test "a second call in one run adds to the same backup directory" {
    lbt_require_jq
    backup_before_mutation test-tool "$SRC/fstab"
    local first="$LAMBOOT_BACKUP_REF"
    backup_before_mutation test-tool "$SRC/esp/lamboot.conf"
    [ "$LAMBOOT_BACKUP_REF" = "$first" ]
    jq -e '(.files | length) == 2' "$first/MANIFEST.json" >/dev/null
    backup_dir_verify "$first"
}

@test "under --dry-run it prints what it would save and creates nothing" {
    LAMBOOT_DRY_RUN=1
    backup_before_mutation test-tool --nvram "$SRC/fstab" 2> "$BATS_TEST_TMPDIR/err"
    grep -qF "DRY-RUN: would back up $SRC/fstab" "$BATS_TEST_TMPDIR/err"
    grep -qF "DRY-RUN: would store the NVRAM" "$BATS_TEST_TMPDIR/err"
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "under --dry-run the backup_ref is still the directory it would use" {
    LAMBOOT_DRY_RUN=1
    backup_before_mutation test-tool "$SRC/fstab" 2>/dev/null
    [[ "$LAMBOOT_BACKUP_REF" == "$LAMBOOT_BACKUP_ROOT/lamboot-test-tool-"* ]]
    [ ! -e "$LAMBOOT_BACKUP_REF" ]
}

@test "a store that can't be written refuses the run with exit 4 before anything else" {
    chmod 0555 "$LAMBOOT_BACKUP_ROOT"
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_before_mutation test-tool "$3"; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$SRC/fstab"
    chmod 0755 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [[ "$output" != *not-reached* ]]
}

@test "a source that can't be read refuses with exit 4 and leaves no half-made backup" {
    chmod 000 "$SRC/fstab"
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_before_mutation test-tool "$3"; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$SRC/fstab"
    chmod 600 "$SRC/fstab"
    [ "$status" -eq 4 ]
    [[ "$output" != *not-reached* ]]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a copy that does not match its source fails verification: exit 4, nothing left" {
    lbt_stub cp 'for last; do :; done; /usr/bin/cp "$@"; find "$last" -type f -exec sh -c "printf X >> \"\$1\"" _ {} \; ; exit 0'
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_before_mutation test-tool "$3"; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$SRC/fstab"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"verif"* ]]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a special file (a socket or device) is refused rather than half-copied" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_before_mutation test-tool /dev/null; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "inside a command substitution it refuses (the variables it sets would be lost)" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; x=$(backup_before_mutation test-tool "$3") || exit 9; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT" "$SRC/fstab"
    [ "$status" -eq 9 ]
    [[ "$stderr" == *"command substitution"* ]]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "a bad tool name is a usage error (exit 1)" {
    run --separate-stderr backup_before_mutation 'Bad Name' "$SRC/fstab"
    [ "$status" -eq 1 ]
}

@test "--nvram stores the efibootmgr listing; a missing efibootmgr refuses with exit 4" {
    lbt_stub efibootmgr 'echo "BootCurrent: 0001"; echo "Boot0001* LamBoot"'
    backup_before_mutation test-tool --nvram "$SRC/fstab"
    grep -q 'Boot0001' "$LAMBOOT_BACKUP_REF/nvram-efibootmgr.txt"
    backup_dir_verify "$LAMBOOT_BACKUP_REF"
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; PATH="/nonexistent"; backup_before_mutation test-tool --nvram; echo not-reached' _ "$LBT_LIB" "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
}

@test "backup_dir_verify fails when a stored byte is flipped or SUCCESS.flag is missing" {
    backup_before_mutation test-tool "$SRC/fstab"
    local d="$LAMBOOT_BACKUP_REF"
    backup_dir_verify "$d"
    printf 'X' >> "$d/files$SRC/fstab"
    run backup_dir_verify "$d"
    [ "$status" -eq 1 ]
    cp "$SRC/fstab" "$d/files$SRC/fstab"
    rm "$d/SUCCESS.flag"
    run backup_dir_verify "$d"
    [ "$status" -eq 1 ]
}

@test "restoring the stored copy returns the original bytes" {
    backup_before_mutation test-tool "$SRC/fstab"
    local before
    before=$(sha256sum < "$SRC/fstab")
    printf 'CORRUPTED\n' > "$SRC/fstab"
    cp -a "$LAMBOOT_BACKUP_REF/files$SRC/fstab" "$SRC/fstab"
    [ "$(sha256sum < "$SRC/fstab")" = "$before" ]
}

@test "backup_dir_new keeps its output and sets nothing a caller relies on being unset" {
    local d
    d=$(backup_dir_new test-tool)
    [ -d "$d" ]
    [ -f "$d/MANIFEST.json" ]
}

@test "a path asked for again keeps its first copy (the backup is of the state before the first change)" {
    backup_before_mutation test-tool "$SRC/fstab"
    local d="$LAMBOOT_BACKUP_REF" original
    original=$(sha256sum < "$SRC/fstab")
    printf 'CHANGED BY THE TOOL\n' > "$SRC/fstab"
    backup_before_mutation test-tool "$SRC/fstab"
    [ "$(sha256sum < "$d/files$SRC/fstab")" = "$original" ]
    backup_dir_verify "$d"
}
