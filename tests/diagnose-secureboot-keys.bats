#!/usr/bin/env bats
# The Secure Boot variables diagnose reads without root: audit mode, the PK,
# KEK, db and dbx lists, the Microsoft 2023 certificates (S9), the signature of
# the first-stage loader and of UKIs against db, and shim's version and SBAT
# generation. Fixture certificates carry only the subject names and dates of
# the real ones; the variables are built by make-esl.py.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness
load support/noseek-efivars

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    export LAMBOOT_DIAGNOSE_TODAY=2026-12-24
}

# sb [ARGS...]: a scan of the Fedora 201 tree (Secure Boot on, user mode) after
# the test has set its variables.
sb() {
    dc_run --category secure_boot "$@"
}

# prep: the fixture, with db holding the 2011 UEFI CA, a PK and the 2011 KEK.
prep() {
    dc_prepare diagnose-fedora-201
    FX="$BATS_TEST_TMPDIR/fx"
    dc_set_keys "$FX/efivars" PK x509:fixture-pk
    dc_set_keys "$FX/efivars" KEK x509:ms-kek-ca-2011
    dc_set_keys "$FX/efivars" db x509:ms-uefi-ca-2011 x509:ms-windows-pca-2011
    dc_set_keys "$FX/efivars" dbx sha256:77
    dc_write_efivar "$FX/efivars" AuditMode 0
    dc_write_efivar "$FX/efivars" DeployedMode 1
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

@test "audit mode is a warning, user and deployed mode pass, and an unreadable variable is a skip" {
    prep
    dc_write_efivar "$FX/efivars" AuditMode 1
    sb
    [ "$(f secure_boot.audit_mode '"\(.severity) \(.status)"')" = "warning warn" ]
    dc_write_efivar "$FX/efivars" AuditMode 0
    sb
    [ "$(f secure_boot.audit_mode '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f secure_boot.audit_mode '.context.deployed_mode')" = "true" ]
    rm -f "$FX/efivars/AuditMode-"*
    sb
    [ "$(f secure_boot.audit_mode '"\(.severity) \(.status)"')" = "info skip" ]
}

@test "PK, KEK, db and dbx are counted from their signature lists" {
    prep
    sb
    [ "$(f secure_boot.pk '"\(.status) \(.context.certificates)"')" = "pass 1" ]
    [ "$(f secure_boot.kek '"\(.status) \(.context.certificates)"')" = "pass 1" ]
    [ "$(f secure_boot.db '"\(.status) \(.context.certificates)"')" = "pass 2" ]
    [ "$(f secure_boot.dbx '"\(.status) \(.context.hashes)"')" = "pass 77" ]
}

@test "an empty db with Secure Boot on is an error, an empty KEK or dbx a warning, a second PK a warning" {
    prep
    dc_set_keys "$FX/efivars" db
    dc_set_keys "$FX/efivars" KEK
    dc_set_keys "$FX/efivars" dbx
    dc_set_keys "$FX/efivars" PK x509:fixture-pk x509:ms-kek-ca-2011
    sb
    [ "$(f secure_boot.db '"\(.severity) \(.status)"')" = "error fail" ]
    [ "$(f secure_boot.kek '"\(.severity) \(.status)"')" = "warning warn" ]
    [ "$(f secure_boot.dbx '"\(.severity) \(.status)"')" = "warning warn" ]
    [ "$(f secure_boot.pk '"\(.severity) \(.status)"')" = "warning warn" ]
    [ "$status" -eq 2 ]
}

@test "no PK in setup mode is information, since the setup mode finding says it" {
    dc_prepare diagnose-fedora-140-setupmode
    FX="$BATS_TEST_TMPDIR/fx"
    sb
    [ "$(f secure_boot.pk '"\(.severity) \(.status)"')" = "info skip" ]
    [ "$(f secure_boot.db '"\(.severity) \(.status)"')" = "info skip" ]
}

@test "a corrupt signature list is a skip that says so, never a count" {
    prep
    { printf '\x07\x00\x00\x00'; head -c 20 /dev/urandom; } > "$FX/efivars/db-$(dc_guid db)"
    sb
    [ "$(f secure_boot.db '.status')" = "skip" ]
    [[ "$(f secure_boot.db '.message')" == *"can't be read as a signature list"* ]]
}

@test "the 2011 chain alone is a warning that names the certificates past their end dates (S9)" {
    prep
    sb
    [ "$(f secure_boot.ms_2023 '"\(.severity) \(.status)"')" = "warning warn" ]
    [ "$(f secure_boot.ms_2023 '.context.db_2023')" = "false" ]
    [ "$(f secure_boot.ms_2023 '.context.db_2011')" = "true" ]
    [[ "$(f secure_boot.ms_2023 '.message')" == *"end dates"* && "$(f secure_boot.ms_2023 '.message')" == *"2026-06-27"* ]]
    [ "$(f secure_boot.ms_2023 '.remediation.action | length')" -ge 0 ]
}

@test "db with the 2023 CAs and the 2023 KEK passes, and says what the shim is signed with" {
    prep
    dc_set_keys "$FX/efivars" db x509:ms-uefi-ca-2011 x509:ms-uefi-ca-2023 x509:ms-windows-uefi-ca-2023
    dc_set_keys "$FX/efivars" KEK x509:ms-kek-ca-2011 x509:ms-kek-2k-ca-2023
    printf 'signed by Microsoft UEFI CA 2023' >> "$FX/esp/EFI/fedora/shimx64.efi"
    sb
    [ "$(f secure_boot.ms_2023 '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f secure_boot.ms_2023 '.context | "\(.db_2023) \(.kek_2023) \(.shim_chain)"')" = "true true 2023" ]
}

@test "a shim signed by the 2011 chain only is a warning beside the 2023 certificates, and an error with no 2011 certificate in db" {
    prep
    dc_set_keys "$FX/efivars" db x509:ms-uefi-ca-2011 x509:ms-uefi-ca-2023
    dc_set_keys "$FX/efivars" KEK x509:ms-kek-2k-ca-2023
    printf 'signed by Microsoft Corporation UEFI CA 2011' >> "$FX/esp/EFI/fedora/shimx64.efi"
    sb
    [ "$(f secure_boot.ms_2023 '"\(.severity) \(.status)"')" = "warning warn" ]
    [ "$(f secure_boot.ms_2023 '.context.shim_chain')" = "2011" ]
    dc_set_keys "$FX/efivars" db x509:ms-uefi-ca-2023 x509:ms-windows-uefi-ca-2023
    sb
    [ "$(f secure_boot.ms_2023 '"\(.severity) \(.status)"')" = "error fail" ]
    [ "$status" -eq 2 ]
}

@test "the Microsoft finding is a skip when the variables can't be read" {
    prep
    rm -f "$FX/efivars/db-"* "$FX/efivars/KEK-"*
    sb
    [ "$(f secure_boot.ms_2023 '.status')" = "skip" ]
}

# signed_stub FILE MARK: a PE with a certificate table, tagged MARK.
signed_stub() {
    python3 -I "$DC_FIXTURES/make-stub.py" "$1" --signed --stub-version ""
    printf '%s' "$2" >> "$1"
}

# sbverify_stub: a stand-in that accepts files tagged VERIFIES-AGAINST-DB.
sbverify_stub() {
    dc_stub sbverify 'f="${@: -1}"; grep -q VERIFIES-AGAINST-DB "$f"'
}

@test "a first-stage loader signed by a db key passes, one signed by another key is an error" {
    prep
    sbverify_stub
    signed_stub "$FX/esp/EFI/fedora/shimx64.efi" VERIFIES-AGAINST-DB
    sb
    [ "$(f secure_boot.signature.bootloader '"\(.severity) \(.status)"')" = "info pass" ]
    signed_stub "$FX/esp/EFI/fedora/shimx64.efi" SOMEONE-ELSE
    sb
    [ "$(f secure_boot.signature.bootloader '"\(.severity) \(.status)"')" = "error fail" ]
    [ "$status" -eq 2 ]
}

@test "an unsigned first-stage loader under Secure Boot is an error" {
    prep
    sbverify_stub
    cp "$DC_FIXTURES/diagnose-common/pe32plus.efi" "$FX/esp/EFI/fedora/shimx64.efi"
    sb
    [ "$(f secure_boot.signature.bootloader '"\(.severity) \(.status)"')" = "error fail" ]
    [[ "$(f secure_boot.signature.bootloader '.title')" == *"unsigned"* ]]
}

@test "the signature check is a skip with Secure Boot off, and without sbverify" {
    prep
    dc_write_efivar "$FX/efivars" SecureBoot 0
    sbverify_stub
    sb
    [ "$(f secure_boot.signature.bootloader '.status')" = "skip" ]
    dc_write_efivar "$FX/efivars" SecureBoot 1
    printf 'command() { if [[ "$1" == -v && "$2" == sbverify ]]; then return 1; fi; builtin command "$@"; }\n' >> "$DC_OVERRIDES"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    sb
    [ "$(f secure_boot.signature.bootloader '.status')" = "skip" ]
    [[ "$(f secure_boot.signature.bootloader '.message')" == *"sbverify"* ]]
}

@test "a UKI signed by db passes, an unsigned one under Secure Boot is an error" {
    prep
    sbverify_stub
    mkdir -p "$FX/esp/EFI/Linux"
    signed_stub "$FX/esp/EFI/Linux/fedora-6.19.9.efi" VERIFIES-AGAINST-DB
    sb
    [ "$(f secure_boot.signature.uki '"\(.severity) \(.status)"')" = "info pass" ]
    cp "$DC_FIXTURES/diagnose-common/pe32plus.efi" "$FX/esp/EFI/Linux/fedora-6.19.9.efi"
    sb
    [ "$(f secure_boot.signature.uki '"\(.severity) \(.status)"')" = "error fail" ]
}

@test "a UKI signed by a key that isn't in db is a warning that points at the MOK list" {
    prep
    sbverify_stub
    mkdir -p "$FX/esp/EFI/Linux"
    signed_stub "$FX/esp/EFI/Linux/fedora-6.19.9.efi" SOMEONE-ELSE
    sb
    [ "$(f secure_boot.signature.uki '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f secure_boot.signature.uki '.message')" == *"MOK"* ]]
}

@test "there is no UKI finding when the ESP holds no UKI" {
    prep
    sbverify_stub
    sb
    [ -z "$(f secure_boot.signature.uki '.id')" ]
}

@test "shim 15.8 and shim 16 are both recognized, with the SBAT generation" {
    prep
    printf 'sbat,1,SBAT Version,sbat,1,https://github.com/rhboot/shim/blob/main/SBAT.md\nshim,4,UEFI shim,shim,1,https://github.com/rhboot/shim\nshim.fedora,1,Fedora,shim,15.8-3.fc43,https://src.fedoraproject.org/rpms/shim\n' >> "$FX/esp/EFI/fedora/shimx64.efi"
    sb
    [ "$(f secure_boot.shim '"\(.severity) \(.status) \(.context.version) \(.context.sbat_generation) \(.context.major)"')" = "info pass 15.8-3.fc43 4 15" ]
    printf 'shim,5,UEFI shim,shim,1,https://github.com/rhboot/shim\nshim.fedora,1,Fedora,shim,16.0-1.fc44,https://x\n' > "$FX/esp/EFI/fedora/shimx64.efi.tail"
    cp "$DC_FIXTURES/diagnose-common/pe32plus.efi" "$FX/esp/EFI/fedora/shimx64.efi"
    cat "$FX/esp/EFI/fedora/shimx64.efi.tail" >> "$FX/esp/EFI/fedora/shimx64.efi"
    sb
    [ "$(f secure_boot.shim '"\(.status) \(.context.version) \(.context.major)"')" = "pass 16.0-1.fc44 16" ]
}

@test "a shim older than the revocation level the firmware holds is a warning" {
    prep
    printf 'shim,3,UEFI shim,shim,1,https://github.com/rhboot/shim\nshim.fedora,1,Fedora,shim,15.7-1,https://x\n' >> "$FX/esp/EFI/fedora/shimx64.efi"
    dc_set_text_var "$FX/efivars" SbatLevelRT $'sbat,1,2023012900\nshim,4\ngrub,3\n'
    sb
    [ "$(f secure_boot.shim '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f secure_boot.shim '.message')" == *"revoked"* ]]
}

@test "a shim that carries no SBAT data is reported as such, not as a failure" {
    prep
    sb
    [ "$(f secure_boot.shim '"\(.severity) \(.status)"')" = "info skip" ]
}

@test "there is no shim finding on a system without shim" {
    dc_prepare diagnose-fedora-391-sdboot
    sb
    [ -z "$(f secure_boot.shim '.id')" ]
}

@test "every output of these checks is valid JSON that validates against the envelope schema" {
    prep
    sbverify_stub
    signed_stub "$FX/esp/EFI/fedora/shimx64.efi" VERIFIES-AGAINST-DB
    sb
    printf '%s' "$output" > "$BATS_TEST_TMPDIR/env.json"
    run python3 -I "$DC_REPO/tests/support/jsonschema_lite.py" "$DC_REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the firmware's SBAT level and Secure Boot state are read where the variable files can't seek" {
    prep
    printf 'shim,3,UEFI shim,shim,1,https://github.com/rhboot/shim\nshim.fedora,1,Fedora,shim,15.7-1,https://x\n' >> "$FX/esp/EFI/fedora/shimx64.efi"
    dc_set_text_var "$FX/efivars" SbatLevelRT $'sbat,1,2023012900\nshim,4\ngrub,3\n'
    lbt_noseek_efivars
    sb
    [ "$(f secure_boot.shim '"\(.severity) \(.status) \(.context.firmware_level)"')" = "warning warn 4" ]
}
