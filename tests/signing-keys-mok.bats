#!/usr/bin/env bats
# Whether a certificate is enrolled in MOK is decided from mokutil's lists, never
# from an exit status. mokutil 0.7.2 answers `--test-key CERT` with exit 0 in
# both cases and says "CERT is not enrolled" or "CERT is already enrolled", so
# the old reading of exit 0 as "enrolled" told people a certificate that was
# never staged needed nothing more. The three states are enrolled (in
# --list-enrolled), staged for the next boot (in --list-new) and neither; a
# mokutil that can't be read is "couldn't tell".

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

teardown() { sk_teardown; }

setup() {
    command -v openssl >/dev/null 2>&1 || skip "openssl not installed"
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    sk_setup
    printf '%s\n' 'require_root() { :; }' > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    openssl req -x509 -newkey rsa:2048 -nodes -keyout mine.key -out mine.pem -subj /CN=lbt-mine -days 2 2>/dev/null
    openssl x509 -in mine.pem -outform DER -out mine.der
    openssl req -x509 -newkey rsa:2048 -nodes -keyout other.key -out other.pem -subj /CN=lbt-other -days 2 2>/dev/null
    : > "$BATS_TEST_TMPDIR/enrolled.list"; : > "$BATS_TEST_TMPDIR/new.list"
    mok_stub
}

# mok_entry CERT FILE: append the block mokutil 0.7.2 prints for a certificate.
mok_entry() {
    local fp
    fp=$(openssl x509 -in "$1" -noout -fingerprint -sha1 | sed 's/^.*=//')
    printf '[key 1]\nSHA1 Fingerprint: %s\nIssuer: CN=x\n\n' "$(printf '%s' "$fp" | tr 'A-F' 'a-f')" >> "$2"
}

# mok_stub: mokutil as 0.7.2 behaves: --test-key exits 0 whatever it finds.
mok_stub() {
    sk_stub mokutil 'echo "mokutil $*" >> "$BATS_TEST_TMPDIR/mokutil.log"
D="$BATS_TEST_TMPDIR"
case "$1" in
  --test-key)
    fp=$(openssl x509 -in "$2" -inform DER -noout -fingerprint -sha1 2>/dev/null || openssl x509 -in "$2" -noout -fingerprint -sha1)
    fp=${fp#*=}
    if grep -qi "${fp}" "$D/enrolled.list"; then echo "$2 is already enrolled"; else echo "$2 is not enrolled"; fi
    exit 0 ;;
  --list-enrolled) [ -n "${MOK_FAIL:-}" ] && { echo "Failed to read MokListRT" >&2; exit 1; }; [ -s "$D/enrolled.list" ] && cat "$D/enrolled.list" || echo "MokListRT is empty"; exit 0 ;;
  --list-new)      [ -n "${MOK_FAIL:-}" ] && { echo "Failed to read MokNew" >&2; exit 1; }; [ -s "$D/new.list" ] && cat "$D/new.list" || echo "MokNew is empty"; exit 0 ;;
  --import)
    # mokutil 0.6.0 and 0.7.2 read DER only, and skip with exit 0.
    openssl x509 -in "$2" -inform DER -noout 2>/dev/null || { echo "Abort!!! $2 is not a valid x509 certificate in DER format" >&2; exit 255; }
    [ -n "${MOK_IN_DB:-}" ] && { echo "SKIP: $2 is already in db"; exit 0; }
    fp=$(openssl x509 -in "$2" -inform DER -noout -fingerprint -sha1); fp=$(echo "${fp#*=}" | tr A-F a-f)
    grep -qi "$fp" "$D/enrolled.list" && { echo "SKIP: $2 is already enrolled"; exit 0; }
    printf "[key 1]\nSHA1 Fingerprint: %s\n" "$fp" >> "$D/new.list"; exit 0 ;;
esac
exit 0'
}

state() {   # state ARGS...: the finding ids of status --cert
    run "$BATS_TEST_TMPDIR/sk-driver" status --cert mine.der --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -r '.findings[].id' | grep -E 'keys\.status\.cert_' || true
}

@test "mokutil 0.7.2 says 'is not enrolled' with exit 0: status --cert reports not enrolled, never enrolled" {
    mok_entry other.pem "$BATS_TEST_TMPDIR/enrolled.list"
    [ "$("$BATS_TEST_TMPDIR/bin/mokutil" --test-key mine.der; echo "rc=$?")" = "$(printf 'mine.der is not enrolled\nrc=0')" ]
    [ "$(state)" = "keys.status.cert_not_enrolled" ]
}

@test "a certificate in --list-enrolled is enrolled, whichever form the file is in" {
    mok_entry mine.pem "$BATS_TEST_TMPDIR/enrolled.list"
    [ "$(state)" = "keys.status.cert_enrolled" ]
    run "$BATS_TEST_TMPDIR/sk-driver" status --cert mine.pem --json
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.cert_enrolled")' >/dev/null
}

@test "a certificate only in --list-new is staged for the next boot: a third state with its own finding" {
    mok_entry mine.pem "$BATS_TEST_TMPDIR/new.list"
    [ "$(state)" = "keys.status.cert_staged" ]
}

@test "another certificate in either list doesn't make this one enrolled or staged" {
    mok_entry other.pem "$BATS_TEST_TMPDIR/enrolled.list"; mok_entry other.pem "$BATS_TEST_TMPDIR/new.list"
    [ "$(state)" = "keys.status.cert_not_enrolled" ]
}

@test "a SHA-256 fingerprint line is read too" {
    fp=$(openssl x509 -in mine.pem -noout -fingerprint -sha256 | sed 's/^.*=//')
    printf '[key 1]\nSHA256 Fingerprint: %s\n' "$fp" > "$BATS_TEST_TMPDIR/enrolled.list"
    [ "$(state)" = "keys.status.cert_enrolled" ]
}

@test "lists that can't be read are 'couldn't tell', and exit 0 from --test-key alone never means enrolled" {
    mok_entry mine.pem "$BATS_TEST_TMPDIR/enrolled.list"
    MOK_FAIL=1 run "$BATS_TEST_TMPDIR/sk-driver" status --cert mine.der --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.cert_unknown")' >/dev/null
    if echo "$output" | jq -e '.findings[] | select(.id=="keys.status.cert_enrolled")' >/dev/null; then echo "reported enrolled"; return 1; fi
    sk_stub mokutil 'exit 0'
    [ "$(state)" = "keys.status.cert_unknown" ]
}

@test "wizard: a certificate that was never staged is staged, not reported as enrolled" {
    mok_entry other.pem "$BATS_TEST_TMPDIR/enrolled.list"
    run "$BATS_TEST_TMPDIR/sk-driver" mok-enrollment-wizard --cert mine.der
    [ "$status" -eq 0 ]
    [[ "$output" != *"Nothing more to do"* ]]
    grep -qx "mokutil --import mine.der" "$BATS_TEST_TMPDIR/mokutil.log"
}

@test "wizard: staged is a pending import (exit 2, nothing staged twice), enrolled is done" {
    mok_entry mine.pem "$BATS_TEST_TMPDIR/new.list"
    run "$BATS_TEST_TMPDIR/sk-driver" mok-enrollment-wizard --cert mine.der
    [ "$status" -eq 2 ]
    if grep -q -- '--import' "$BATS_TEST_TMPDIR/mokutil.log"; then echo "staged twice"; return 1; fi
    : > "$BATS_TEST_TMPDIR/new.list"; mok_entry mine.pem "$BATS_TEST_TMPDIR/enrolled.list"
    run "$BATS_TEST_TMPDIR/sk-driver" mok-enrollment-wizard --cert mine.der
    [ "$status" -eq 0 ]
    [[ "$output" == *"Enrolled"* ]]
}

@test "mok-enroll hands mokutil the DER form of a PEM certificate" {
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-enroll mine.pem --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.mok_enroll.staged")' >/dev/null
}

@test "mok-enroll doesn't report a staging that mokutil skipped" {
    export MOK_IN_DB=1
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-enroll mine.der --json
    [ "$status" -eq 3 ]
    echo "$output" | jq -e '[.findings[].id] | index("keys.mok_enroll.staged") == null' >/dev/null
}

@test "mok-delete of a certificate that is nowhere stages nothing" {
    mok_entry other.pem "$BATS_TEST_TMPDIR/enrolled.list"
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-delete mine.der --yes --json
    [ "$status" -eq 3 ]
    echo "$output" | jq -e '[.findings[].id] | index("keys.mok_delete.staged") == null' >/dev/null
}
