#!/usr/bin/env bats
# status online: the two findings that were both titled "Mode:" have distinct
# titles, and PK, KEK, db and dbx are read from the firmware's variables (the
# signature lists a firmware keeps), with the certificates' subjects and end
# dates, the hashes counted, and the Microsoft 2023 certificates named.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers
load support/noseek-efivars

teardown() { sk_teardown; }

setup() {
    command -v openssl >/dev/null 2>&1 || skip "openssl not installed"
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    sk_setup
    mkdir -p "$BATS_TEST_TMPDIR/efivars"
    EV="$BATS_TEST_TMPDIR/efivars"
    GLOBAL=8be4df61-93ca-11d2-aa0d-00e098032b8c
    SECDB=d719b2cb-3d3a-4596-a3bc-dad00e67656f
    printf '\x06\x00\x00\x00\x01' > "$EV/SecureBoot-$GLOBAL"
    printf '\x06\x00\x00\x00\x00' > "$EV/SetupMode-$GLOBAL"
}

mkcert() {   # mkcert NAME SUBJECT: NAME.der
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/$1.key" -out "$BATS_TEST_TMPDIR/$1.pem" -subj "$2" -days 400 2>/dev/null
    openssl x509 -in "$BATS_TEST_TMPDIR/$1.pem" -outform DER -out "$BATS_TEST_TMPDIR/$1.der"
}

# esl_var FILE DER... [--hashes N]: a variable file (attribute word, then signature lists).
esl_var() {
    python3 - "$@" <<'PY'
import struct, sys
out, args = sys.argv[1], sys.argv[2:]
X509 = bytes([161, 89, 192, 165, 228, 148, 167, 74, 135, 181, 171, 21, 92, 43, 240, 114])
SHA256 = bytes([0x26, 0x16, 0xc4, 0xc1, 0x4c, 0x50, 0x92, 0x40, 0xac, 0xa9, 0x41, 0xf9, 0x36, 0x93, 0x43, 0x28])
owner = bytes(16)
buf = struct.pack("<I", 7)
hashes = 0
if "--hashes" in args:
    i = args.index("--hashes"); hashes = int(args[i + 1]); args = args[:i] + args[i + 2:]
for path in args:
    der = open(path, "rb").read()
    sig = owner + der
    buf += X509 + struct.pack("<III", 28 + len(sig), 0, len(sig)) + sig
for n in range(hashes):
    sig = owner + bytes([n]) * 32
    buf += SHA256 + struct.pack("<III", 28 + len(sig), 0, len(sig)) + sig
open(out, "wb").write(buf)
PY
}

# root ignores LAMBOOT_EFIVARS_DIR, so the tool is run with its directory lookup
# replaced: the same files are read as root and as a user
findings() {
    printf '_lamboot_efivars_dir() { printf %%s %q; }\n' "$EV" > "$BATS_TEST_TMPDIR/efivars.sh"
    sk_driver "$BATS_TEST_TMPDIR/efivars.sh"
    run "$BATS_TEST_TMPDIR/sk-driver" status --json
    [ "$status" -eq 0 ]
}
field() { echo "$output" | jq -r "$1"; }

@test "the tool's mode and the firmware's mode have different titles, and the firmware's says what it is" {
    findings
    [ "$(field '.findings[] | select(.id=="keys.status.mode") | .title')" = "Tool mode: user" ]
    [ "$(field '.findings[] | select(.id=="keys.status.setup_mode") | .title')" = "Firmware mode: User Mode (setup mode is off)" ]
    printf '\x06\x00\x00\x00\x01' > "$EV/SetupMode-$GLOBAL"
    findings
    [ "$(field '.findings[] | select(.id=="keys.status.setup_mode") | .title')" = "Firmware mode: Setup Mode (no Platform Key is enrolled)" ]
}

@test "PK, KEK, db and dbx are read: certificates with subject and end date, hashes counted" {
    mkcert pk "/CN=lbt PK/O=Lamco"; mkcert kek "/CN=Microsoft Corporation KEK 2K CA 2023/O=Microsoft Corporation"
    mkcert db1 "/CN=Microsoft UEFI CA 2023/O=Microsoft Corporation"; mkcert db2 "/CN=Windows UEFI CA 2023/O=Microsoft Corporation"
    esl_var "$EV/PK-$GLOBAL" "$BATS_TEST_TMPDIR/pk.der"
    esl_var "$EV/KEK-$GLOBAL" "$BATS_TEST_TMPDIR/kek.der"
    esl_var "$EV/db-$SECDB" "$BATS_TEST_TMPDIR/db1.der" "$BATS_TEST_TMPDIR/db2.der"
    esl_var "$EV/dbx-$SECDB" --hashes 3
    findings
    [[ "$(field '[.findings[] | select(.id=="keys.status.var_PK") | .context.certificates[].subject] | join(";")')" == *"lbt PK"* ]]
    [ "$(field '.findings[] | select(.id=="keys.status.var_db") | .context.certificates | length')" -eq 2 ]
    [ "$(field '.findings[] | select(.id=="keys.status.var_dbx") | .context.hashes')" -eq 3 ]
    [ "$(field '.findings[] | select(.id=="keys.status.var_dbx") | .context.certificates | length')" -eq 0 ]
    [[ "$(field '.findings[] | select(.id=="keys.status.var_db") | .context.certificates[0].not_after')" == *"20"* ]]
    [ "$(field '.findings[] | select(.id=="keys.status.var_PK") | .context.present')" = true ]
}

@test "a variable that isn't there is reported absent, not skipped silently" {
    mkcert pk "/CN=lbt PK"
    esl_var "$EV/PK-$GLOBAL" "$BATS_TEST_TMPDIR/pk.der"
    findings
    [ "$(field '.findings[] | select(.id=="keys.status.var_KEK") | .context.present')" = false ]
    [ "$(field '.findings[] | select(.id=="keys.status.var_db") | .context.present')" = false ]
}

@test "the Microsoft 2023 certificates are named: present, and absent" {
    mkcert kek "/CN=Microsoft Corporation KEK 2K CA 2023/O=Microsoft Corporation"
    mkcert db1 "/CN=Microsoft UEFI CA 2023/O=Microsoft Corporation"; mkcert db2 "/CN=Microsoft Corporation UEFI CA 2011/O=Microsoft Corporation"
    esl_var "$EV/KEK-$GLOBAL" "$BATS_TEST_TMPDIR/kek.der"
    esl_var "$EV/db-$SECDB" "$BATS_TEST_TMPDIR/db1.der" "$BATS_TEST_TMPDIR/db2.der"
    findings
    [ "$(field '.findings[] | select(.id=="keys.status.ms_2023") | .context | "\(.db_2023) \(.db_2011) \(.windows_2023) \(.kek_2023) \(.kek_2011)"')" = "true true false true false" ]
    esl_var "$EV/db-$SECDB" "$BATS_TEST_TMPDIR/db2.der"
    findings
    [ "$(field '.findings[] | select(.id=="keys.status.ms_2023") | .context.db_2023')" = false ]
}

@test "a MOK count of 0 says why: the list is shim's, and a UKI started by the firmware has no shim" {
    sk_stub mokutil 'case "$1" in --list-enrolled) echo "MokListRT is empty" ;; --list-new) echo "MokNew is empty" ;; esac; exit 0'
    findings
    [[ "$(field '.findings[] | select(.id=="keys.status.mok_count") | .message')" == *"shim"* ]]
}

@test "the offline status still reports through the variable-store file" {
    : > disk.img
    printf '%s\n' "offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ESP='$BATS_TEST_TMPDIR/esp'; }" > "$BATS_TEST_TMPDIR/overrides.sh"
    mkdir -p "$BATS_TEST_TMPDIR/esp/EFI/BOOT"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    sk_stub virt-fw-vars 'printf "%s\n" "PK                  : blob: 1250 bytes"'
    printf 'vars' > vars.fd
    run "$BATS_TEST_TMPDIR/sk-driver" status --offline disk.img --vars-file vars.fd --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.var_PK") | .context.present == true' >/dev/null
}

@test "PK and db certificates are read where the variable files can't seek" {
    mkcert pk "/CN=lbt PK/O=Lamco"
    esl_var "$EV/PK-$GLOBAL" "$BATS_TEST_TMPDIR/pk.der"
    lbt_noseek_efivars
    findings
    [[ "$(field '[.findings[] | select(.id=="keys.status.var_PK") | .context.certificates[].subject] | join(";")')" == *"lbt PK"* ]]
}
