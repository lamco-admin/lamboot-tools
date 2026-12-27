#!/usr/bin/env bats
# backup and restore-backup leave no gpg-agent behind that they started: the
# agent is stopped when the run ends, on success, on an error and on a signal,
# and one the person already had is left running. gpg and its agent are the real
# ones, in the test's own GNUPGHOME: what gpg-connect-agent prints and returns
# with no agent differs between gpg versions, and a stand-in got it wrong.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

teardown() { sk_teardown; }

setup() {
    sk_setup
    lbt_need gpg gpgconf gpg-connect-agent
    mkdir keys; printf 'cert' > keys/db.crt
    sk_secret "$BATS_TEST_TMPDIR/pp"
}

# agent_pid: the process id of this GNUPGHOME's agent, nothing when there is none.
agent_pid() {
    gpg-connect-agent --no-autostart 'GETINFO pid' /bye 2>/dev/null | awk '$1 == "D" { print $2 }'
}

backup() {
    "$SK_TOOL" backup --keys-dir keys --output k.tar.gpg --passphrase "file:$BATS_TEST_TMPDIR/pp"
}

restore() {
    "$SK_TOOL" restore-backup k.tar.gpg --keys-dir "$1" --passphrase "file:$BATS_TEST_TMPDIR/$2"
}

@test "backup and restore-backup stop the agent they started" {
    [ -z "$(agent_pid)" ]
    run backup
    [ "$status" -eq 0 ]
    [ -z "$(agent_pid)" ]
    run restore back pp
    [ "$status" -eq 0 ]
    [ "$(cat back/db.crt)" = cert ]
    [ -z "$(agent_pid)" ]
}

@test "an error from gpg still stops the agent" {
    backup
    sk_secret "$BATS_TEST_TMPDIR/wrong" not-the-passphrase
    run restore back wrong
    [ "$status" -ne 0 ]
    [ -z "$(agent_pid)" ]
}

@test "a SIGTERM while gpg runs stops the agent as well" {
    # the real gpg, then a wait that the signal cuts short
    sk_stub gpg "\"$(command -v gpg)\" \"\$@\" || exit; sleep 8"
    run timeout -s TERM 4 "$SK_TOOL" backup --keys-dir keys --output k.tar.gpg --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 124 ]
    [ -z "$(agent_pid)" ]
}

@test "an agent that was already running is left running" {
    gpgconf --launch gpg-agent
    before=$(agent_pid)
    [ -n "$before" ]
    run backup
    [ "$status" -eq 0 ]
    [ "$(agent_pid)" = "$before" ]
    run restore back pp
    [ "$status" -eq 0 ]
    [ "$(agent_pid)" = "$before" ]
}
