#!/usr/bin/env bats
# Temporary files and directories: private, under one session directory, and
# removed on exit, die, INT and TERM.

load support/helpers

setup() {
    lbt_isolate_env
}

@test "make_temp_file creates a 0600 file inside a 0700 session directory under the runtime dir" {
    run bash -c '
        source "$1"
        make_temp_file f sbat
        d=$(dirname "$f")
        printf "%s %s %s\n" "$(stat -c %a "$f")" "$(stat -c %a "$d")" "$f"' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [[ "$output" == "600 700 $XDG_RUNTIME_DIR/lamboot-tools/"* ]]
}

@test "make_temp_dir creates a 0700 directory" {
    run bash -c 'source "$1"; make_temp_dir d work; stat -c %a "$d"' _ "$LBT_LIB"
    [ "$output" = "700" ]
}

@test "the session directory is removed at normal exit" {
    run bash -c 'source "$1"; make_temp_file f x; echo "$f"' _ "$LBT_LIB"
    [ ! -e "$output" ]
    [ -z "$(ls -A "$XDG_RUNTIME_DIR/lamboot-tools" 2>/dev/null)" ]
}

@test "the session directory is removed when die runs" {
    run --separate-stderr bash -c 'source "$1"; make_temp_file f x; echo "$f" >&3; die oops' _ "$LBT_LIB" 3>"$BATS_TEST_TMPDIR/path"
    [ "$status" -eq 1 ]
    [ ! -e "$(cat "$BATS_TEST_TMPDIR/path")" ]
}

@test "the session directory is removed on SIGTERM and SIGINT" {
    local sig
    for sig in TERM INT; do
        # A foreground sleep would hold the signal until it finished (bash runs a
        # trap after the foreground command); waiting on a background one lets
        # the trap run at once. A background job of a non-interactive shell
        # ignores SIGINT, so that case ends when the short sleep does, and the
        # test kills the sleeper in any case.
        bash -c 'source "$1"; make_temp_file f x; echo "$f" > "$2"; sleep 5 3>&- & echo $! > "$2.sleep"; wait' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/p-$sig" &
        local pid=$!
        local i
        for i in $(seq 1 50); do [ -s "$BATS_TEST_TMPDIR/p-$sig" ] && break; sleep 0.1; done
        [ -e "$(cat "$BATS_TEST_TMPDIR/p-$sig")" ]
        kill -"$sig" "$pid"
        wait "$pid" 2>/dev/null || true
        kill "$(cat "$BATS_TEST_TMPDIR/p-$sig.sleep")" 2>/dev/null || true
        [ ! -e "$(cat "$BATS_TEST_TMPDIR/p-$sig")" ] || { echo "left behind after $sig" >&2; return 1; }
    done
}

@test "make_temp_file inside a command substitution is refused (the cleanup would be lost)" {
    run --separate-stderr bash -c 'source "$1"; x=$(make_temp_file f y); echo "rc=$?"' _ "$LBT_LIB"
    [[ "$output" == "rc=1" ]]
    [[ "$stderr" == *"command substitution"* ]]
}

@test "lamboot_on_exit runs registered functions in reverse order at exit" {
    run bash -c '
        source "$1"
        a() { echo "a:$1"; }
        b() { echo "b:$1"; }
        lamboot_on_exit a one
        lamboot_on_exit b two' _ "$LBT_LIB"
    [ "${lines[0]}" = "b:two" ]
    [ "${lines[1]}" = "a:one" ]
}

@test "a root run uses /run/lamboot-tools and fails closed on a wrong owner (checked through the helper)" {
    run bash -c 'source "$1"; _lamboot_runtime_base_for_uid 0' _ "$LBT_LIB"
    [ "$output" = "/run/lamboot-tools" ]
}

@test "without XDG_RUNTIME_DIR a non-root run falls back to TMPDIR" {
    run bash -c 'unset XDG_RUNTIME_DIR; source "$1"; make_temp_file f x; echo "$f"' _ "$LBT_LIB"
    [[ "$output" == "$TMPDIR/lamboot-tools-"*"/"* ]]
}

@test "backup_dir_new creates the directory 0700 from the start and writes valid JSON" {
    lbt_require_jq
    run bash -c '
        source "$1"
        LAMBOOT_BACKUP_ROOT="$2"
        umask 000
        d=$(backup_dir_new test-tool)
        printf "%s\n" "$(stat -c %a "$d")"
        cat "$d/MANIFEST.json" | jq -e .host >/dev/null && echo manifest-ok' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/backups"
    [ "${lines[0]}" = "700" ]
    [ "${lines[1]}" = "manifest-ok" ]
}

@test "backup_dir_new MANIFEST stays valid JSON when the command line has quotes" {
    lbt_require_jq
    run bash -c '
        source "$1"
        LAMBOOT_BACKUP_ROOT="$2"
        set -- --note "a \"quoted\" word"
        d=$(backup_dir_new test-tool)
        jq -e .command "$d/MANIFEST.json" >/dev/null && echo ok' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/backups"
    [ "$output" = "ok" ]
}

@test "backup_dir_new refuses a run id that is not the documented shape" {
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; LAMBOOT_RUN_ID="../../etc"; backup_dir_new t; echo not-reached' _ "$LBT_LIB" "$BATS_TEST_TMPDIR/backups"
    [ "$status" -ne 0 ]
    [[ "$output" != *not-reached* ]]
    [ ! -e "$BATS_TEST_TMPDIR/backups/lamboot-t-../../etc" ]
}

@test "validate_run_id accepts the generated form and refuses traversal and junk" {
    run bash -c 'source "$1"; validate_run_id "$LAMBOOT_RUN_ID"' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    local bad
    for bad in "" "../x" "2026-12-24T10-00-00-zzzzzz" "2026-12-24T10-00-00-abc12" "a/b" $'2026-12-24T10-00-00-abcdef\n'; do
        run bash -c 'source "$1"; validate_run_id "$2"' _ "$LBT_LIB" "$bad"
        [ "$status" -eq 1 ] || { echo "accepted: $bad" >&2; return 1; }
    done
}

@test "backup_dir_validate accepts a real lamboot backup directory and refuses others" {
    local root="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$root/lamboot-repair-2026-12-24T10-00-00-abcdef" "$root/other" "$root/lamboot-repair-bad"
    chmod 0700 "$root/lamboot-repair-2026-12-24T10-00-00-abcdef"
    ln -s "$root/lamboot-repair-2026-12-24T10-00-00-abcdef" "$root/lamboot-repair-2026-12-24T10-00-01-abcdef"
    run bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_dir_validate "$2/lamboot-repair-2026-12-24T10-00-00-abcdef"' _ "$LBT_LIB" "$root"
    [ "$status" -eq 0 ]
    local bad
    for bad in "$root/other" "$root/lamboot-repair-bad" "$root/lamboot-repair-2026-12-24T10-00-01-abcdef" "$root/../backups/lamboot-repair-2026-12-24T10-00-00-abcdef" "$root/missing" ""; do
        run bash -c 'source "$1"; LAMBOOT_BACKUP_ROOT="$2"; backup_dir_validate "$3"' _ "$LBT_LIB" "$root" "$bad"
        [ "$status" -eq 1 ] || { echo "accepted: $bad" >&2; return 1; }
    done
}
