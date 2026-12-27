#!/usr/bin/env bats
# lamboot-uki-build asks for a key's passphrase on /dev/tty only when its
# standard input is a terminal and nothing asked for an unattended run (--yes,
# --auto, or a passphrase source other than prompt). A kernel-update hook or a
# cron job has no one to ask: the tool exits 7 at once, naming the options, and
# never waits on a terminal it was only started from.
#
# A controlling terminal is made with script(1), under timeout so a regression
# is a failed test and not a hang. Typed input goes to script's own standard
# input; a tool that wrongly read /dev/tty would consume it and sign.

# pty-under-timeout: the prompt must be shown to open /dev/tty only on a real terminal
bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

TYPED="lbt-typed-5582"

setup() {
    command -v script >/dev/null 2>&1 || skip "script(1) not installed"
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    uki_setup
    openssl genrsa -aes256 -passout "pass:$TYPED" -out "$BATS_TEST_TMPDIR/enc.key" 2048 2>/dev/null
    openssl req -x509 -new -key "$BATS_TEST_TMPDIR/enc.key" -passin "pass:$TYPED" -out "$BATS_TEST_TMPDIR/enc.crt" -subj /CN=lbt-enc -days 2
    uki_stub u 0x0
    SIGN=("$UKI_TOOL" sign "$BATS_TEST_TMPDIR/u.efi" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --output "$BATS_TEST_TMPDIR/signed.efi")
}

on_terminal() {
    local input="$1" cmd; shift
    printf -v cmd '%q ' "$@"
    printf '%b' "$input" | timeout 120 script -qefc "$cmd" /dev/null
}

on_terminal_stdin_null() {
    local cmd
    printf -v cmd '%q ' "$@"
    printf '%s\n' "$TYPED" | timeout 120 script -qefc "$cmd </dev/null" /dev/null
}

@test "sign with an encrypted key, a terminal and standard input /dev/null: exit 7 naming the options, nothing typed is read" {
    run on_terminal_stdin_null "${SIGN[@]}"
    [ "$status" -eq 7 ]
    [[ "$output" == *"file:PATH"* && "$output" == *"fd:N"* && "$output" == *"env:VAR"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/signed.efi" ]
}

@test "sign --yes on a terminal is exit 7: --yes never opens the terminal for a passphrase" {
    run on_terminal "$TYPED\n" "${SIGN[@]}" --yes
    [ "$status" -eq 7 ]
    [ ! -e "$BATS_TEST_TMPDIR/signed.efi" ]
}

@test "sign --auto on a terminal is exit 7 as well" {
    run on_terminal "$TYPED\n" "${SIGN[@]}" --auto
    [ "$status" -eq 7 ]
    [ ! -e "$BATS_TEST_TMPDIR/signed.efi" ]
}

@test "the prompt on a real terminal still works and the image verifies" {
    run on_terminal "$TYPED\n" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Passphrase for the signing key"* ]]
    sbverify --cert "$BATS_TEST_TMPDIR/enc.crt" "$BATS_TEST_TMPDIR/signed.efi"
}

@test "no terminal at all and no passphrase source: exit 7 naming every source, and it doesn't wait" {
    run --separate-stderr setsid "${SIGN[@]}" < <(printf '%s\n' "$TYPED")
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"file:PATH"* && "$stderr" == *"fd:N"* && "$stderr" == *"env:VAR"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/signed.efi" ]
}

@test "file:, env: and fd: sources sign on a terminal without a prompt" {
    printf '%s\n' "$TYPED" > "$BATS_TEST_TMPDIR/pass"; chmod 0600 "$BATS_TEST_TMPDIR/pass"
    run on_terminal "" "${SIGN[@]}" --passphrase "file:$BATS_TEST_TMPDIR/pass"
    [ "$status" -eq 0 ]
    [[ "$output" != *"Passphrase for"* ]]
    rm "$BATS_TEST_TMPDIR/signed.efi"
    run on_terminal "" env "LBT_PP=$TYPED" "${SIGN[@]}" --passphrase env:LBT_PP
    [ "$status" -eq 0 ]
    rm "$BATS_TEST_TMPDIR/signed.efi"
    run on_terminal "" bash -c '"$@" 7< "$0"' "$BATS_TEST_TMPDIR/pass" "${SIGN[@]}" --passphrase fd:7
    [ "$status" -eq 0 ]
    sbverify --cert "$BATS_TEST_TMPDIR/enc.crt" "$BATS_TEST_TMPDIR/signed.efi"
}
