#!/usr/bin/env bats
# --passphrase SOURCE (08 item 5, decision rows 19 and 20): prompt, file:PATH,
# fd:N and env:VAR; a literal secret is refused. The canary tests prove a
# secret is never in any process's command line, in the JSON envelope's
# command field, in output, or left in a file; the cleanup tests prove the
# decrypted key is gone after a normal exit and after a signal.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

CANARY=lbt-canary-passphrase-7731

teardown() { sk_teardown; }

setup() {
    lbt_need openssl
    lbt_need jq
    sk_setup
    sk_secret "$BATS_TEST_TMPDIR/pp" "$CANARY"
    # records the arguments of every openssl call and what the process itself saw
    # of its command line and environment (sk_observe), then runs the real one
    real=$(command -v openssl)
    sk_stub_observed openssl 'echo "openssl $*" >> "$BATS_TEST_TMPDIR/openssl.argv"; exec '"$real"' "$@"'
}

canary_nowhere_but_the_source() {
    # no file anywhere under the scratch folder holds the secret, except the file that was the source
    local hits
    hits=$(grep -rl --binary-files=text -- "$CANARY" "$BATS_TEST_TMPDIR" 2>/dev/null | grep -v -e "/pp$" -e '/seen\.cmdline$' -e '/seen\.environ$' -e '/pp-env$' || true)
    [ -z "$hits" ] || { echo "secret found in: $hits"; return 1; }
}

@test "file: source: the canary is in no command line, no argv, no output and no leftover file" {
    run --separate-stderr "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp" --json
    [ "$status" -eq 0 ]
    [[ "$output" != *"$CANARY"* ]]
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/openssl.argv"
    grep -q -- "-passout file:$BATS_TEST_TMPDIR/pp" "$BATS_TEST_TMPDIR/openssl.argv"
    echo "$output" | jq -e '.command | contains("--passphrase file:")' >/dev/null
    # openssl did run, and neither its command line nor its environment held the secret
    grep -q "openssl genrsa" "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.environ"
    canary_nowhere_but_the_source
    # and the key really is encrypted with it
    openssl pkey -in k/db.key -passin "file:$BATS_TEST_TMPDIR/pp" -noout
}

@test "env: source: only the variable's name is on the command line" {
    LBT_SECRET="$CANARY" run --separate-stderr "$SK_TOOL" generate --type db --output k/db --passphrase env:LBT_SECRET --json
    [ "$status" -eq 0 ]
    [[ "$output" != *"$CANARY"* ]]
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/openssl.argv"
    grep -q -- "-passout env:LBT_SECRET" "$BATS_TEST_TMPDIR/openssl.argv"
    echo "$output" | jq -e '.command | contains("--passphrase env:LBT_SECRET")' >/dev/null
    canary_nowhere_but_the_source
    printf '%s\n' "$CANARY" > "$BATS_TEST_TMPDIR/pp-env"
    openssl pkey -in k/db.key -passin "file:$BATS_TEST_TMPDIR/pp-env" -noout
}

@test "env: with an empty or unset variable is refused (exit 4) before anything is written" {
    run --separate-stderr env -u LBT_NOPE "$SK_TOOL" generate --type db --output k/db --passphrase env:LBT_NOPE
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"LBT_NOPE is empty or unset"* ]]
    [ ! -e k ]
}

@test "fd: source: read from a descriptor, copied only into the private directory, gone afterward" {
    run --separate-stderr "$SK_TOOL" generate --type db --output k/db --passphrase fd:7 --json 7< "$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [[ "$output" != *"$CANARY"* ]]
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.environ"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/openssl.argv"
    canary_nowhere_but_the_source
    openssl pkey -in k/db.key -passin "file:$BATS_TEST_TMPDIR/pp" -noout
}

@test "a literal passphrase on the command line is refused and never echoed, in any output" {
    run --separate-stderr "$SK_TOOL" --json generate --type db --output k/db --passphrase "$CANARY"
    [ "$status" -eq 1 ]
    [[ "$output$stderr" != *"$CANARY"* ]]
    echo "$output" | jq -e '.command | contains("***")' >/dev/null
    [ ! -e k ]
    run --separate-stderr "$SK_TOOL" generate --type db --output k/db "--passphrase=$CANARY"
    [ "$status" -eq 1 ]
    [[ "$output$stderr" != *"$CANARY"* ]]
    [[ "$stderr" == *"prompt, file:PATH, fd:N or env:VAR"* ]]
    run "$SK_TOOL" generate --type db --output k/db --passphrase env:bad-name
    [ "$status" -eq 1 ]
    run "$SK_TOOL" generate --type db --output k/db --passphrase fd:x
    [ "$status" -eq 1 ]
}

@test "a passphrase file that others can read, a symlink, or one that is empty is refused" {
    chmod 0644 "$BATS_TEST_TMPDIR/pp"
    run --separate-stderr "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"readable by others"* ]]
    chmod 0400 "$BATS_TEST_TMPDIR/pp"
    ln -s "$BATS_TEST_TMPDIR/pp" link.pass
    run --separate-stderr "$SK_TOOL" generate --type db --output k/db --passphrase "file:$PWD/link.pass"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"symlink"* ]]
    : > empty.pass; chmod 0600 empty.pass
    run "$SK_TOOL" generate --type db --output k/db --passphrase "file:$PWD/empty.pass"
    [ "$status" -eq 4 ]
    run "$SK_TOOL" generate --type db --output k/db --passphrase "file:$PWD/missing.pass"
    [ "$status" -eq 4 ]
    [ ! -e k ]
}

@test "prompt with no terminal is exit 7 with the way out, and the tool never reads the script's stdin" {
    run --separate-stderr setsid "$SK_TOOL" generate --type db --output k/db < <(printf '%s\n%s\n' "$CANARY" "$CANARY")
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"no terminal"* ]]
    [ ! -e k ]
}

@test "generate-hierarchy: env:VAR is refused (one value can't be three passphrases)" {
    run --separate-stderr env LBT_SECRET="$CANARY" "$SK_TOOL" generate-hierarchy --output-dir h --passphrase env:LBT_SECRET
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"three distinct passphrases"* ]]
    [ ! -e h ]
}

@test "generate-hierarchy: file:DIR/ with a missing kek.pass stops before any key is written" {
    mkdir pw; sk_secret pw/pk.pass one-aaaa; sk_secret pw/db.pass three-cccc
    run --separate-stderr "$SK_TOOL" generate-hierarchy --output-dir h --passphrase file:pw/
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"kek.pass"* ]]
    [ ! -e h/KEK.key ]
}

# ── unattended signing: the decrypted key lives only in the private directory ──

signing_fixture() {
    openssl genrsa -aes256 -passout "file:$BATS_TEST_TMPDIR/pp" -out enc.key 2048 2>/dev/null
    openssl req -x509 -new -key enc.key -passin "file:$BATS_TEST_TMPDIR/pp" -subj /CN=lbt -days 3 -out enc.crt 2>/dev/null
    printf 'binary payload\n' > bin.efi
    # sbsign stand-in: records what --key points at, holds when asked, then "signs"
    sk_stub_observed sbsign 'key=""; out=""; in=""
while [ $# -gt 0 ]; do case "$1" in --key) key="$2"; shift 2;; --output) out="$2"; shift 2;; --cert) shift 2;; *) in="$1"; shift;; esac; done
echo "$key" >> "$BATS_TEST_TMPDIR/sbsign.keypath"
head -1 "$key" > "$BATS_TEST_TMPDIR/sbsign.keyhead"
[ -n "${LBT_HOLD:-}" ] && sleep 30
cp "$in" "$out"'
}

@test "sign-binary with an encrypted key and no terminal signs through a decrypted copy that is gone afterward" {
    signing_fixture
    run --separate-stderr "$SK_TOOL" sign-binary bin.efi --key enc.key --cert enc.crt --no-sbat --output signed.efi --passphrase "file:$BATS_TEST_TMPDIR/pp" --json
    [ "$status" -eq 0 ]
    [ "$(cat signed.efi)" = "binary payload" ]
    grep -q "BEGIN PRIVATE KEY" "$BATS_TEST_TMPDIR/sbsign.keyhead"            # sbsign got the decrypted key
    keypath=$(cat "$BATS_TEST_TMPDIR/sbsign.keypath")
    [[ "$keypath" == "$XDG_RUNTIME_DIR"/lamboot-tools/session.*/*.key ]]      # inside the private session directory
    [ ! -e "$keypath" ]                                                      # and removed
    [ -z "$(find "$XDG_RUNTIME_DIR" -name '*.key' 2>/dev/null)" ]
    grep -q 'sbsign .*--key' "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.cmdline"
    ! grep -q -- "$CANARY" "$BATS_TEST_TMPDIR/seen.environ"
    [[ "$output" != *"$CANARY"* ]]
    canary_nowhere_but_the_source
}

@test "a SIGTERM while sbsign runs leaves no decrypted key anywhere" {
    signing_fixture
    LBT_HOLD=1 run timeout -s TERM 3 "$SK_TOOL" sign-binary bin.efi --key enc.key --cert enc.crt --no-sbat --output signed.efi --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -ne 0 ]
    keypath=$(cat "$BATS_TEST_TMPDIR/sbsign.keypath")
    grep -q "BEGIN PRIVATE KEY" "$BATS_TEST_TMPDIR/sbsign.keyhead"
    sleep 0.5
    [ ! -e "$keypath" ]
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.key' 2>/dev/null)" ]
    [ ! -e signed.efi ]
    [ -z "$(find . -name '.signed.efi.lamboot-tmp*')" ]
}

@test "sign-binary with a wrong passphrase stops (exit 4), names the key and leaves nothing" {
    signing_fixture
    sk_secret "$BATS_TEST_TMPDIR/wrong" not-the-passphrase
    run --separate-stderr "$SK_TOOL" sign-binary bin.efi --key enc.key --cert enc.crt --no-sbat --output signed.efi --passphrase "file:$BATS_TEST_TMPDIR/wrong"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"enc.key couldn't be decrypted"* ]]
    [ ! -e signed.efi ]
    [ ! -e "$BATS_TEST_TMPDIR/sbsign.keypath" ]
}

@test "an unencrypted key needs no passphrase and is passed to sbsign as it is" {
    signing_fixture
    openssl pkey -in enc.key -passin "file:$BATS_TEST_TMPDIR/pp" -out plain.key
    run "$SK_TOOL" sign-binary bin.efi --key plain.key --cert enc.crt --no-sbat --output signed.efi
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/sbsign.keypath")" = "plain.key" ]
}

@test "sign-binary in place backs up the original first and replaces it by rename" {
    signing_fixture
    openssl pkey -in enc.key -passin "file:$BATS_TEST_TMPDIR/pp" -out plain.key
    sk_stub sbsign 'out=""; in=""; while [ $# -gt 0 ]; do case "$1" in --key|--cert) shift 2;; --output) out="$2"; shift 2;; *) in="$1"; shift;; esac; done; printf signed- > "$out"; cat "$in" >> "$out"'
    run "$SK_TOOL" sign-binary bin.efi --key plain.key --cert enc.crt --no-sbat
    [ "$status" -eq 0 ]
    [ "$(cat bin.efi)" = "signed-binary payload" ]
    saved=$(find "$LAMBOOT_BACKUP_ROOT" -path '*files*' -name bin.efi)
    [ "$(cat "$saved")" = "binary payload" ]
}
