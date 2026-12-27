#!/usr/bin/env bats
# The passphrase prompt is for a person at a terminal. The tool opens /dev/tty
# only when its standard input is a terminal and nothing asked for an
# unattended run (--yes, --auto, or a passphrase source other than prompt).
# Otherwise it exits 7 at once, in words that name the options, and never waits
# on whatever terminal the script was started from.
#
# A controlling terminal is made with script(1) (a pty), run under timeout so a
# regression is a failed test and never a hang. Typed input is given to script
# on its own standard input: a tool that wrongly read /dev/tty would consume it
# and make a key, which the tests look for.

# pty-under-timeout: the prompt must be shown to open /dev/tty only on a real terminal
bats_require_minimum_version 1.5.0

SK_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SK_TOOL="$SK_REPO/tools/lamboot-signing-keys"
TYPED="lbt-typed-4471"

setup() {
    command -v script >/dev/null 2>&1 || skip "script(1) not installed"
    command -v openssl >/dev/null 2>&1 || skip "openssl not installed"
    export LAMBOOT_LIB_DIR="$SK_REPO/lib"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg" TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lock"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$XDG_RUNTIME_DIR" "$TMPDIR" "$LAMBOOT_BACKUP_ROOT" "$BATS_TEST_TMPDIR/work"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    cd "$BATS_TEST_TMPDIR/work"
}

# on_terminal INPUT COMMAND...: run COMMAND with a controlling terminal, INPUT
# typed at it. The command's own exit status is the result.
on_terminal() {
    local input="$1" cmd; shift
    printf -v cmd '%q ' "$@"
    printf '%b' "$input" | timeout 120 script -qefc "$cmd" /dev/null
}

# on_terminal_stdin_null COMMAND...: a controlling terminal exists but the
# command's standard input is /dev/null (the shape of a cron job started from a
# login shell, or a pipeline).
on_terminal_stdin_null() {
    local cmd
    printf -v cmd '%q ' "$@"
    printf '%s\n%s\n' "$TYPED" "$TYPED" | timeout 120 script -qefc "$cmd </dev/null" /dev/null
}

@test "generate with a terminal but standard input /dev/null: exit 7 naming the options, no key, nothing typed is read" {
    run --separate-stderr on_terminal_stdin_null "$SK_TOOL" generate --type db --output k/db
    [ "$status" -eq 7 ]
    [[ "$output$stderr" == *"file:PATH"* && "$output$stderr" == *"fd:N"* && "$output$stderr" == *"env:VAR"* ]]
    [ ! -e k ]
}

@test "generate --yes on a terminal is exit 7 with the way out: --yes never opens the terminal for a passphrase" {
    run on_terminal "$TYPED\n$TYPED\n" "$SK_TOOL" generate --type db --output k/db --yes
    [ "$status" -eq 7 ]
    [[ "$output" == *"file:PATH"* ]]
    [ ! -e k ]
}

@test "generate --auto on a terminal is exit 7 as well" {
    run on_terminal "$TYPED\n$TYPED\n" "$SK_TOOL" generate --type db --output k/db --auto
    [ "$status" -eq 7 ]
    [ ! -e k ]
}

@test "the passphrase prompt on a real terminal still works, twice for a new key, and the key opens with it" {
    run on_terminal "$TYPED\n$TYPED\n" "$SK_TOOL" generate --type db --output k/db
    [ "$status" -eq 0 ]
    [[ "$output" == *"Passphrase for the db key"* ]]
    grep -q ENCRYPTED k/db.key
    openssl pkey -in k/db.key -passin "pass:$TYPED" -noout
}

@test "two different answers at the prompt are refused and no key is left" {
    run on_terminal "$TYPED\nother-9\n" "$SK_TOOL" generate --type db --output k/db
    [ "$status" -eq 4 ]
    [[ "$output" == *"differ"* ]]
    [ ! -e k/db.key ]
}

@test "no terminal at all and no passphrase source: exit 7, the message names every source, and it doesn't wait" {
    run --separate-stderr setsid "$SK_TOOL" generate --type db --output k/db < <(printf '%s\n' "$TYPED")
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"file:PATH"* && "$stderr" == *"fd:N"* && "$stderr" == *"env:VAR"* ]]
    [ ! -e k ]
}

@test "file:, env: and fd: sources work on a terminal and never put anything on it" {
    printf '%s\n' "$TYPED" > pass; chmod 0600 pass
    run on_terminal "" "$SK_TOOL" generate --type db --output a/db --passphrase "file:$PWD/pass"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Passphrase for"* ]]
    run on_terminal "" env "LBT_PP=$TYPED" "$SK_TOOL" generate --type db --output b/db --passphrase env:LBT_PP
    [ "$status" -eq 0 ]
    [[ "$output" != *"Passphrase for"* ]]
    run on_terminal "" bash -c '"$0" generate --type db --output c/db --passphrase fd:7 7< pass' "$SK_TOOL"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Passphrase for"* ]]
    openssl pkey -in a/db.key -passin "pass:$TYPED" -noout
    openssl pkey -in b/db.key -passin "pass:$TYPED" -noout
    openssl pkey -in c/db.key -passin "pass:$TYPED" -noout
}

@test "sign-binary with an encrypted key and no way to ask: exit 7 on a terminal with standard input /dev/null" {
    printf '%s\n' "$TYPED" > pass; chmod 0600 pass
    "$SK_TOOL" generate --type db --output k/db --passphrase "file:$PWD/pass" >/dev/null
    printf 'binary' > b.efi
    run on_terminal_stdin_null "$SK_TOOL" sign-binary b.efi --key k/db.key --cert k/db.crt --no-sbat --output out.efi
    [ "$status" -eq 7 ]
    [ ! -e out.efi ]
}

@test "generate-hierarchy: terminal with standard input /dev/null is exit 7 and writes nothing" {
    run on_terminal_stdin_null "$SK_TOOL" generate-hierarchy --output-dir h
    [ "$status" -eq 7 ]
    [ ! -e h/PK.key ]
}
