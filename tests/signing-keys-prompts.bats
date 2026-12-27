#!/usr/bin/env bats
# The confirmations of lamboot-signing-keys and lamboot-uki-build against the
# rule: --yes answers the confirmation of the operation the user named on the
# command line (a documented unattended form of a released command keeps
# working), --auto and --force alone don't answer it, and a typed word on
# standard input answers it when no flag does. Every unattended form here runs
# with standard input /dev/null inside the quoted command, so a prompt that
# waited would end at once as end of input and could never hang the suite.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

setup_file() {
    command -v openssl >/dev/null 2>&1 || return 0
    export SK_CERTS="$BATS_FILE_TMPDIR/certs"; mkdir -p "$SK_CERTS"
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$SK_CERTS/k.key" -out "$SK_CERTS/c.pem" -subj "/CN=lbt-prompts" -days 30 2>/dev/null
    openssl x509 -in "$SK_CERTS/c.pem" -outform DER -out "$SK_CERTS/c.der"
}

teardown() { sk_teardown; }

setup() {
    command -v openssl >/dev/null 2>&1 || skip "openssl not installed"
    sk_setup
    printf '%s\n' 'require_root() { :; }' > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    sk_stub mokutil 'echo "mokutil $*" >> "$BATS_TEST_TMPDIR/mokutil.log"'
}

staged() { [ -s "$BATS_TEST_TMPDIR/mokutil.log" ] && grep -q -- '--delete' "$BATS_TEST_TMPDIR/mokutil.log"; }
not_staged() { if staged; then echo "mokutil --delete was run"; return 1; fi; }

@test "mok-delete --yes stages the deletion with standard input /dev/null (0.9.2: --yes answered it)" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" --yes < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 0 ]
    staged
    [[ "$stderr" == *"confirmation given by --yes"* ]]
}

@test "mok-delete -y is the same as --yes" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" -y < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 0 ]
    staged
}

@test "mok-delete --auto alone doesn't answer it (exit 5, nothing staged)" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" --auto < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 5 ]
    not_staged
}

@test "mok-delete --force alone doesn't answer it (exit 5, nothing staged)" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" --force < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 5 ]
    not_staged
}

@test "mok-delete with no flag and standard input /dev/null declines without waiting" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 5 ]
    not_staged
}

@test "mok-delete takes the typed word delete, and a wrong word declines" {
    run --separate-stderr bash -c 'echo delete | "$0" mok-delete "$1"' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 0 ]
    staged
    rm -f "$BATS_TEST_TMPDIR/mokutil.log"
    run --separate-stderr bash -c 'echo yes | "$0" mok-delete "$1"' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 5 ]
    not_staged
}

@test "mok-delete --dry-run asks nothing and stages nothing" {
    run --separate-stderr bash -c '"$0" mok-delete "$1" --dry-run < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$SK_CERTS/c.der"
    [ "$status" -eq 0 ]
    not_staged
}

@test "the help says --yes answers mok-delete" {
    run "$SK_TOOL" help mok-delete
    [ "$status" -eq 0 ]
    [[ "$output" == *"--yes"* ]]
    [[ "$output" != *"no flag skips it"* ]]
}

@test "the wizard's question about generating a key declines on end of input and creates nothing" {
    cert="$BATS_TEST_TMPDIR/none/db.der"
    run --separate-stderr bash -c '"$0" mok-enrollment-wizard --cert "$1" < /dev/null' "$BATS_TEST_TMPDIR/sk-driver" "$cert"
    [ "$status" -eq 5 ]
    [ ! -e "$BATS_TEST_TMPDIR/none" ]
}
