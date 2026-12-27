#!/usr/bin/env bats
# make_temp_file and make_temp_dir with a third argument, tmpfs: the object must
# live in memory (a decrypted key or an initrd copy must never reach a disk), so
# there is no fall back to TMPDIR. The filesystem type is read through a seam.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    _lamboot_fs_type() { printf 'tmpfs'; }
}

@test "a tmpfs file is a 0600 file under the runtime directory" {
    make_temp_file key unlock tmpfs
    [ -f "$key" ]
    [ "$(stat -c %a "$key")" = "600" ]
    [[ "$key" == "$XDG_RUNTIME_DIR/lamboot-tools/session."*/unlock.* ]]
}

@test "a tmpfs directory is a 0700 directory there" {
    make_temp_dir work unlock tmpfs
    [ -d "$work" ]
    [ "$(stat -c %a "$work")" = "700" ]
    [[ "$work" == "$XDG_RUNTIME_DIR/lamboot-tools/session."* ]]
}

@test "on a directory that isn't tmpfs it fails, writes nothing, and doesn't fall back to TMPDIR" {
    _lamboot_fs_type() { printf 'ext4'; }
    local rc=0
    make_temp_file key unlock tmpfs 2> "$BATS_TEST_TMPDIR/err" || rc=$?
    [ "$rc" -eq 1 ]
    grep -q 'not in memory' "$BATS_TEST_TMPDIR/err"
    [ -z "$(ls -A "$TMPDIR")" ]
    [ ! -e "$XDG_RUNTIME_DIR/lamboot-tools" ] || [ -z "$(ls -A "$XDG_RUNTIME_DIR/lamboot-tools")" ]
}

@test "a non-root run with no XDG_RUNTIME_DIR has no tmpfs directory, and fails" {
    unset XDG_RUNTIME_DIR
    local rc=0
    make_temp_dir work unlock tmpfs 2> "$BATS_TEST_TMPDIR/err" || rc=$?
    [ "$rc" -eq 1 ]
    grep -q 'no directory in memory' "$BATS_TEST_TMPDIR/err"
    [ -z "$(ls -A "$TMPDIR")" ]
}

@test "ramfs counts as memory" {
    _lamboot_fs_type() { printf 'ramfs'; }
    make_temp_file key unlock tmpfs
    [ -f "$key" ]
}

@test "a third argument other than tmpfs is refused" {
    local rc=0
    make_temp_file key unlock disk 2>/dev/null || rc=$?
    [ "$rc" -eq 1 ]
}

@test "the two-argument form is unchanged and may land on disk" {
    _lamboot_fs_type() { printf 'ext4'; }
    make_temp_file key unlock
    [ -f "$key" ]
}

@test "a tmpfs object is refused inside a command substitution, like any other" {
    run --separate-stderr bash -c 'source "$1"; x=$(make_temp_file f y tmpfs); echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
    [[ "$stderr" == *"command substitution"* ]]
}

@test "the tmpfs session directory is removed when the run ends" {
    run bash -c 'source "$1"; _lamboot_fs_type() { printf tmpfs; }; make_temp_file f y tmpfs; echo "$f" > "$2"' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/path"
    [ "$status" -eq 0 ]
    [ ! -e "$(cat "$BATS_TEST_TMPDIR/path")" ]
    [ ! -e "$(dirname "$(cat "$BATS_TEST_TMPDIR/path")")" ]
}

@test "the tmpfs session directory is removed when the tool dies" {
    run bash -c 'source "$1"; _lamboot_fs_type() { printf tmpfs; }; make_temp_file f y tmpfs; echo "$f" > "$2"; die boom' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/path"
    [ "$status" -eq 1 ]
    [ ! -e "$(dirname "$(cat "$BATS_TEST_TMPDIR/path")")" ]
}
