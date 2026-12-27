#!/usr/bin/env bats
# lamboot-signing-keys uses the shared library where it once carried its own
# copy: varstore_add_db for ovmf-vars, offline_target_check and the offline
# mode for status --offline, a memory directory for a passphrase and a
# decrypted key, and the library's reader for the Secure Boot variables.
# Behavior stays the same except where the library version is the fix, and
# each of those is pinned here.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

setup_file() {
    command -v openssl >/dev/null 2>&1 || return 0
    export SK_CERTS="$BATS_FILE_TMPDIR/certs"; mkdir -p "$SK_CERTS"
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$SK_CERTS/k.key" -out "$SK_CERTS/c.pem" -subj "/CN=lbt-swaps" -days 30 2>/dev/null
    openssl x509 -in "$SK_CERTS/c.pem" -outform DER -out "$SK_CERTS/c.der"
}

teardown() { sk_teardown; }

setup() {
    command -v openssl >/dev/null 2>&1 || skip "openssl not installed"
    sk_setup
}

# --- varstore_add_db ---------------------------------------------------------

@test "ovmf-vars has no virt-fw-vars command line of its own: the library builds the store" {
    [ -z "$(grep -- 'virt-fw-vars --input' "$SK_TOOL" | grep -v -- '--print')" ]
    grep -q 'varstore_add_db' "$SK_TOOL"
}

@test "ovmf-vars through the library: owner GUID and a PEM certificate, output built aside and renamed" {
    printf 'stock template' > tpl.fd
    sk_stub virt-fw-vars 'echo "$*" >> "$BATS_TEST_TMPDIR/vfv.log"
out=""; inp=""
while [ $# -gt 0 ]; do case "$1" in --output) out="$2"; shift 2;; --input) inp="$2"; shift 2;; --print) exit 0;; --add-db) shift 3;; *) shift;; esac; done
[ -n "$out" ] && { cat "$inp" > "$out"; printf "+cert" >> "$out"; }'
    run "$SK_TOOL" ovmf-vars out.fd --cert "$SK_CERTS/c.der" --template tpl.fd
    [ "$status" -eq 0 ]
    grep -q -- "--add-db 4c414d42-4f4f-5400-0000-000000000001 " "$BATS_TEST_TMPDIR/vfv.log"
    [ -z "$(grep 'c.der' "$BATS_TEST_TMPDIR/vfv.log")" ]
    [ "$(cat out.fd)" = "stock template+cert" ]
    [ -z "$(ls -A . | grep -v -e '^out.fd$' -e '^tpl.fd$')" ]
}

@test "ovmf-vars of a template that isn't a variable store: refused up front, nothing created, a previous output kept (library check)" {
    printf 'junk' > tpl.fd; printf 'previous output' > out.fd
    sk_stub virt-fw-vars 'case "$*" in *--print*) exit 1;; esac; exit 1'
    run --separate-stderr "$SK_TOOL" ovmf-vars out.fd --cert "$SK_CERTS/c.pem" --template tpl.fd
    [ "$status" -ne 0 ]
    [ "$(cat out.fd)" = "previous output" ]
    [ -z "$(find . -name '.out.fd.*')" ]
    [[ "$stderr" == *"variable store"* ]]
    run "$SK_TOOL" ovmf-vars fresh.fd --cert "$SK_CERTS/c.pem" --template tpl.fd
    [ "$status" -ne 0 ]
    [ ! -e fresh.fd ]
}

# --- offline_target_check ----------------------------------------------------

@test "status --offline of a directory is exit 4: it is neither a block device nor an image file" {
    mkdir not-a-disk
    run --separate-stderr "$SK_TOOL" status --offline not-a-disk
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"neither a block device nor an image file"* ]]
}

@test "status --offline of a missing path is exit 4 and of an unreadable image is exit 4" {
    run "$SK_TOOL" status --offline no-such-disk.img
    [ "$status" -eq 4 ]
    : > locked.img; chmod 000 locked.img
    [ "$EUID" -ne 0 ] || skip "root reads any file"
    run --separate-stderr "$SK_TOOL" status --offline locked.img
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"can't be read"* ]]
}

# --- the offline mode --------------------------------------------------------

offline_driver() {
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP/EFI/BOOT"
    : > disk.img
    printf '%s\n' "offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ESP='$ESP'; echo \"\$*\" >> '$BATS_TEST_TMPDIR/offline.log'; }" > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
}

@test "status --offline attaches read-only, and under --dry-run in the inspect mode so the plan still reads the guest" {
    offline_driver
    run "$BATS_TEST_TMPDIR/sk-driver" status --offline disk.img
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "disk.img ro" ]
    : > "$BATS_TEST_TMPDIR/offline.log"
    run "$BATS_TEST_TMPDIR/sk-driver" status --offline disk.img --dry-run
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "disk.img inspect" ]
}

# --- memory directory --------------------------------------------------------

signing_fixture() {
    sk_secret "$BATS_TEST_TMPDIR/pp"
    openssl genrsa -aes256 -passout "file:$BATS_TEST_TMPDIR/pp" -out enc.key 2048 2>/dev/null
    openssl req -x509 -new -key enc.key -passin "file:$BATS_TEST_TMPDIR/pp" -subj /CN=lbt -days 3 -out enc.crt 2>/dev/null
    printf 'binary payload\n' > bin.efi
    sk_stub sbsign 'key=""; out=""; in=""
while [ $# -gt 0 ]; do case "$1" in --key) key="$2"; shift 2;; --output) out="$2"; shift 2;; --cert) shift 2;; *) in="$1"; shift;; esac; done
echo "$key" >> "$BATS_TEST_TMPDIR/sbsign.keypath"
cp "$in" "$out"'
}

@test "the decrypted key is kept in memory when the runtime directory is tmpfs (asked of the library)" {
    signing_fixture
    printf '%s\n' "_lamboot_fs_type() { echo \"asked \$1\" >> '$BATS_TEST_TMPDIR/fs.log'; printf tmpfs; }" > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" sign-binary bin.efi --key enc.key --cert enc.crt --no-sbat --output signed.efi --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [[ "$(cat "$BATS_TEST_TMPDIR/fs.log")" == "asked $XDG_RUNTIME_DIR/lamboot-tools" ]]
    [[ "$(cat "$BATS_TEST_TMPDIR/sbsign.keypath")" == "$XDG_RUNTIME_DIR"/lamboot-tools/session.*/*.key ]]
    [[ "$stderr" != *"on disk"* ]]
}

@test "with no memory directory the run still works in the private session directory and says the key briefly touches a disk" {
    signing_fixture
    printf '%s\n' "_lamboot_fs_type() { printf ext4; }" > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" sign-binary bin.efi --key enc.key --cert enc.crt --no-sbat --output signed.efi --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ "$(cat signed.efi)" = "binary payload" ]
    [[ "$stderr" == *"not in memory"* ]]
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.key' 2>/dev/null)" ]
}

# --- the Secure Boot variables -----------------------------------------------

@test "status reads the Secure Boot variables through the library: a non-root run follows LAMBOOT_EFIVARS_DIR" {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    [ -d /sys/firmware/efi ] || skip "this host has no /sys/firmware/efi, which the status check looks for first"
    mkdir -p efivars
    printf '\x06\x00\x00\x00\x01' > efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c
    printf '\x06\x00\x00\x00\x00' > efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c
    LAMBOOT_EFIVARS_DIR="$PWD/efivars" run "$SK_TOOL" status --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.secure_boot") | .context.enabled == true' >/dev/null
}

@test "the tool no longer carries its own reader of the variable files" {
    [ -z "$(grep -n '_efivar_byte' "$SK_TOOL")" ]
}
