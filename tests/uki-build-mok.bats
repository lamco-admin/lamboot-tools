#!/usr/bin/env bats
# install's trust report says "a MOK" only when the signing certificate is in
# mokutil's enrolled list. mokutil 0.7.2 exits 0 from --test-key whether or not
# the certificate is enrolled, so the exit status decides nothing; a staged
# certificate (--list-new) isn't enrolled yet either.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    uki_setup; uki_root; uki_keys
    uki_secure_boot 1
    uki_add_kernel 6.8.12-amd64
    FP=$(openssl x509 -in "$BATS_TEST_TMPDIR/db.crt" -noout -fingerprint -sha1 | sed 's/^.*=//' | tr 'A-F' 'a-f')
}

install_json() {
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/db.key" --cert "$BATS_TEST_TMPDIR/db.crt" --json
    [ "$status" -eq 0 ]
}

trusted_by_mok() { echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.signer_trusted") | .title | contains("MOK")' >/dev/null; }

@test "a certificate in --list-enrolled is trusted as a MOK" {
    uki_stub_on_path mokutil 'case "$1" in --list-enrolled) printf "[key 1]\nSHA1 Fingerprint: '"$FP"'\n" ;; --list-new) echo "MokNew is empty" ;; --test-key) echo "$2 is already enrolled" ;; esac; exit 0'
    install_json
    trusted_by_mok
}

@test "mokutil 0.7.2's 'is not enrolled' with exit 0 is not trusted" {
    uki_stub_on_path mokutil 'case "$1" in --list-enrolled) echo "MokListRT is empty" ;; --list-new) echo "MokNew is empty" ;; --test-key) echo "$2 is not enrolled" ;; esac; exit 0'
    install_json
    if trusted_by_mok; then echo "reported a MOK on an exit code alone"; return 1; fi
}

@test "a mokutil that only exits 0 is not trusted either, and a staged certificate isn't enrolled yet" {
    uki_stub_on_path mokutil 'exit 0'
    install_json
    if trusted_by_mok; then echo "reported a MOK on an exit code alone"; return 1; fi
    rm -rf "$ESP/EFI/Linux"/*; rm -rf "$LAMBOOT_BACKUP_ROOT"/* "$STAGE"
    uki_stub_on_path mokutil 'case "$1" in --list-enrolled) echo "MokListRT is empty" ;; --list-new) printf "[key 1]\nSHA1 Fingerprint: '"$FP"'\n" ;; --test-key) echo "$2 is not enrolled" ;; esac; exit 0'
    install_json
    if trusted_by_mok; then echo "reported a staged certificate as enrolled"; return 1; fi
}
