#!/usr/bin/env bats
# lamboot-signing-keys: key files are never overwritten (T1-05), the MOK guard
# reads a certificate in either form (T1-17), ovmf-vars passes the owner GUID
# (T1-18), the key lifecycle gaps of T1-26, --mode, and the offline status.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

setup_file() {
    command -v openssl >/dev/null 2>&1 || return 0
    export SK_CERTS="$BATS_FILE_TMPDIR/certs"; mkdir -p "$SK_CERTS"
    local bits
    for bits in 2048 4096; do
        openssl req -x509 -newkey "rsa:$bits" -nodes -keyout "$SK_CERTS/k$bits.key" -out "$SK_CERTS/c$bits.pem" -subj "/CN=lbt$bits" -days 30 2>/dev/null
        openssl x509 -in "$SK_CERTS/c$bits.pem" -outform DER -out "$SK_CERTS/c$bits.der"
    done
}

teardown() { sk_teardown; }

setup() {
    lbt_need openssl
    sk_setup
}

root_driver() {
    printf '%s\n' 'require_root() { :; }' > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
}

@test "generate-hierarchy refuses to overwrite and names every existing file (T1-05)" {
    mkdir -p out; chmod 0700 out
    for f in PK.key PK.crt KEK.key; do printf 'old %s' "$f" > "out/$f"; done
    sk_secret "$BATS_TEST_TMPDIR/pp"
    run --separate-stderr "$SK_TOOL" generate-hierarchy --output-dir out --passphrase "file:$BATS_TEST_TMPDIR/pp" --json
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.exists.refused") | .message | contains("out/PK.key") and contains("out/PK.crt") and contains("out/KEK.key")' >/dev/null
    [ "$(cat out/PK.key)" = "old PK.key" ]
    [ ! -e out/db.key ]
}

@test "a second generate-hierarchy run is exit 4 and the first run's keys are byte for byte unchanged" {
    sk_secret "$BATS_TEST_TMPDIR/pp-pk" pk-passphrase-aaaa
    sk_secret "$BATS_TEST_TMPDIR/pp-kek" kek-passphrase-bbbb
    sk_secret "$BATS_TEST_TMPDIR/pp-db" db-passphrase-cccc
    mkdir pw; cp "$BATS_TEST_TMPDIR/pp-pk" pw/pk.pass; cp "$BATS_TEST_TMPDIR/pp-kek" pw/kek.pass; cp "$BATS_TEST_TMPDIR/pp-db" pw/db.pass
    run "$SK_TOOL" generate-hierarchy --output-dir keys --cn-prefix Lbt --passphrase file:pw/
    [ "$status" -eq 0 ]
    [ "$(stat -c %a keys)" = 700 ]
    [ "$(stat -c %a keys/PK.key)" = 600 ]
    openssl x509 -in keys/PK.crt -noout -subject | grep -q "Lbt Platform Key"
    openssl x509 -in keys/db.crt -noout -text | grep -q "Public-Key: (2048 bit)"
    # each key opens with its own passphrase and not with another's
    openssl pkey -in keys/PK.key -passin file:pw/pk.pass -noout
    run openssl pkey -in keys/PK.key -passin file:pw/db.pass -noout
    [ "$status" -ne 0 ]
    before=$(sha256sum keys/PK.key keys/KEK.key keys/db.key)
    run --separate-stderr "$SK_TOOL" generate-hierarchy --output-dir keys --passphrase file:pw/
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"keys/PK.key"* ]]
    [ "$before" = "$(sha256sum keys/PK.key keys/KEK.key keys/db.key)" ]
}

@test "--force moves existing key files aside with a timestamp instead of overwriting" {
    sk_secret "$BATS_TEST_TMPDIR/pp"
    "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp"
    first=$(sha256sum < k/db.key)
    run "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    run "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp" --force
    [ "$status" -eq 0 ]
    [ "$first" != "$(sha256sum < k/db.key)" ]
    moved=$(ls k/db.key.* | head -1)
    [ "$first" = "$(sha256sum < "$moved")" ]
}

mok_run() {   # mok_run CERT [ARGS]: the tool as root with mokutil stubbed
    root_driver
    sk_stub mokutil 'echo "mokutil $*" >> "$BATS_TEST_TMPDIR/mokutil.log"'
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-enroll "$@" --json
}

@test "mok-enroll refuses a 4096-bit certificate in DER form as it does in PEM form (T1-17)" {
    mok_run "$SK_CERTS/c4096.pem"; pem_status=$status
    mok_run "$SK_CERTS/c4096.der"; der_status=$status
    [ "$pem_status" -eq 4 ]
    [ "$der_status" -eq 4 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.mok_enroll.rsa4096_refused")' >/dev/null
    [ ! -e "$BATS_TEST_TMPDIR/mokutil.log" ]
}

@test "mok-enroll stages a 2048-bit certificate in either form" {
    mok_run "$SK_CERTS/c2048.der"
    [ "$status" -eq 0 ]
    mok_run "$SK_CERTS/c2048.pem"
    [ "$status" -eq 0 ]
    [ "$(grep -c 'import' "$BATS_TEST_TMPDIR/mokutil.log")" -eq 2 ]
}

@test "mok-enroll with --force-4096 stages the large certificate" {
    mok_run "$SK_CERTS/c4096.der" --force-4096
    [ "$status" -eq 0 ]
    grep -q "import $SK_CERTS/c4096.der" "$BATS_TEST_TMPDIR/mokutil.log"
}

@test "mok-enroll refuses a file that isn't a certificate instead of assuming 2048" {
    printf 'not a certificate\n' > junk.der
    mok_run junk.der
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"isn't a certificate"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/mokutil.log" ]
}

@test "mok-delete asks for the typed word delete, and nothing is staged until it is typed" {
    root_driver
    sk_stub mokutil 'echo "mokutil $*" >> "$BATS_TEST_TMPDIR/mokutil.log"'
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-delete "$SK_CERTS/c2048.der" < /dev/null
    [ "$status" -eq 5 ]
    [ ! -e "$BATS_TEST_TMPDIR/mokutil.log" ]
    run --separate-stderr "$BATS_TEST_TMPDIR/sk-driver" mok-delete "$SK_CERTS/c2048.der" <<< "delete"
    [ "$status" -eq 0 ]
    grep -q "delete" "$BATS_TEST_TMPDIR/mokutil.log"
}

@test "ovmf-vars gives --add-db the owner GUID and the certificate, builds aside and renames (T1-18)" {
    lbt_need jq
    printf 'stock template' > tpl.fd
    sk_stub virt-fw-vars 'echo "$*" >> "$BATS_TEST_TMPDIR/vfv.log"
out=""; inp=""
while [ $# -gt 0 ]; do case "$1" in --output) out="$2"; shift 2;; --input) inp="$2"; shift 2;; --print) exit 0;; --add-db) shift 3;; *) shift;; esac; done
[ -n "$out" ] && { cat "$inp" > "$out"; printf "+cert" >> "$out"; }'
    run "$SK_TOOL" ovmf-vars out.fd --cert "$SK_CERTS/c2048.der" --template tpl.fd
    [ "$status" -eq 0 ]
    grep -q -- "--add-db 4c414d42-4f4f-5400-0000-000000000001 " "$BATS_TEST_TMPDIR/vfv.log"
    # --add-db was given a PEM copy, not the DER file
    if grep -q "c2048.der" "$BATS_TEST_TMPDIR/vfv.log"; then echo "this must not match: grep -q c2048.der $BATS_TEST_TMPDIR/vfv.log"; return 1; fi
    [ "$(cat out.fd)" = "stock template+cert" ]
    [ -z "$(ls -A . | grep -v -e '^out.fd$' -e '^tpl.fd$')" ]
}

@test "a failing virt-fw-vars leaves no plausible output file and keeps the old one" {
    printf 'stock template' > tpl.fd; printf 'previous output' > out.fd
    sk_stub virt-fw-vars 'case "$*" in *--print*) exit 0;; esac; echo "argument --add-db: expected 2 arguments" >&2; exit 2'
    run --separate-stderr "$SK_TOOL" ovmf-vars out.fd --cert "$SK_CERTS/c2048.pem" --template tpl.fd
    [ "$status" -ne 0 ]
    [ "$(cat out.fd)" = "previous output" ]
    [ -z "$(find . -name '.out.fd.lamboot-tmp*')" ]
    ls "$LAMBOOT_BACKUP_ROOT" | grep -q lamboot-signing-keys
}

@test "ovmf-vars with no output yet creates nothing when virt-fw-vars fails" {
    printf 'stock template' > tpl.fd
    sk_stub virt-fw-vars 'case "$*" in *--print*) exit 0;; esac; exit 2'
    run "$SK_TOOL" ovmf-vars fresh.fd --cert "$SK_CERTS/c2048.pem" --template tpl.fd
    [ "$status" -ne 0 ]
    [ ! -e fresh.fd ]
}

@test "generate validates --size, --type, --days and --cn (T1-26 d, g)" {
    for bad in "--size 1024" "--size 3072" "--size abc" "--type foo" "--days 0" "--days x"; do
        run "$SK_TOOL" generate $bad --output "x/k" --dry-run
        [ "$status" -eq 1 ] || { echo "$bad exited $status"; return 1; }
    done
    run "$SK_TOOL" generate --cn $'evil\nextendedKeyUsage = serverAuth' --output x/k --dry-run
    [ "$status" -eq 1 ]
    run "$SK_TOOL" generate --cn 'My $HOME key' --output x/k --dry-run
    [ "$status" -eq 1 ]
    run "$SK_TOOL" generate --type db --size 2048 --cn 'My db Key 2026' --output x/k --dry-run
    [ "$status" -eq 0 ]
    [ ! -e x ]
}

@test "--mode: user refuses the release-engineering commands, bad values exit 1, user defaults under XDG_DATA_HOME" {
    run --separate-stderr "$SK_TOOL" --mode user generate-hierarchy --dry-run
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"release-engineering"* ]]
    run "$SK_TOOL" --mode user sign-binary x --key k --cert c
    [ "$status" -eq 4 ]
    run "$SK_TOOL" --mode user rotate db
    [ "$status" -eq 4 ]
    run "$SK_TOOL" --mode bogus generate --dry-run
    [ "$status" -eq 1 ]
    run --separate-stderr "$SK_TOOL" --mode user generate --type db --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"$XDG_DATA_HOME/lamboot/keys/db.{key,crt,der}"* ]]
    run --separate-stderr "$SK_TOOL" --mode release-eng generate --type db --dry-run
    [[ "$stderr" == *"./keys-gen/db.{key,crt,der}"* ]]
    run --separate-stderr "$SK_TOOL" generate --type db --dry-run
    [[ "$stderr" == *"./db.{key,crt,der}"* ]]
}

@test "status shows the effective mode and reads AuditMode" {
    lbt_need jq
    mkdir -p efivars
    printf '\x06\x00\x00\x00\x01' > efivars/AuditMode-8be4df61-93ca-11d2-aa0d-00e098032b8c
    printf '\x06\x00\x00\x00\x00' > efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c
    printf '\x06\x00\x00\x00\x01' > efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c
    # root ignores LAMBOOT_EFIVARS_DIR, so the tool is run with its directory
    # lookup replaced
    printf '_lamboot_efivars_dir() { printf %%s %q; }\n' "$PWD/efivars" > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    run "$BATS_TEST_TMPDIR/sk-driver" status --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.audit_mode") | .context.audit_mode == true' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.mode") | .context.mode == "user"' >/dev/null
}

@test "status --offline reads the disk's ESP and the --vars-file image, not the host's firmware" {
    lbt_need jq
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP/EFI/BOOT"; printf 'x' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    : > disk.img; printf 'vars' > vars.fd
    printf '%s\n' "offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ESP='$ESP'; }" > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    sk_stub virt-fw-vars 'printf "%s\n" "PK                  : blob: 1250 bytes" "KEK                 : blob: 2000 bytes" "db                  : blob: 4225 bytes"'
    sk_stub sbverify 'echo "signature 1"; exit 0'
    run "$BATS_TEST_TMPDIR/sk-driver" status --offline disk.img --vars-file vars.fd --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '[.findings[] | select(.id|startswith("keys.status.var_")) | .context | "\(.variable)=\(.present)"] | sort == ["KEK=true","PK=true","db=true","dbx=false"]' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.esp_signatures") | .context.signed == 1' >/dev/null
    if echo "$output" | jq -e '.findings[] | select(.id=="keys.status.secure_boot")' >/dev/null; then echo "this must not match: echo $output | jq -e '.findings[] | select(.id==keys.stat"; return 1; fi
}

@test "status --offline with a missing disk exits 4, and the other subcommands that have no offline form exit 6" {
    run --separate-stderr "$SK_TOOL" status --offline /var/tmp/lbtools-w4-no-such-disk
    [ "$status" -eq 4 ]
    run --separate-stderr "$SK_TOOL" generate --offline disk.img
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"lamboot-signing-keys generate has no offline form"* ]]
}

@test "inspect: an expired certificate is an error finding and exit 2 (T1-26 c)" {
    lbt_need jq
    sk_stub date 'if [ "$*" = "+%s" ]; then echo 9999999999; else exec /usr/bin/date "$@"; fi'
    run "$SK_TOOL" inspect "$SK_CERTS/c2048.pem" --json
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.inspect.expired") | .severity == "error"' >/dev/null
}

@test "inspect warns when the CA flag and the key usage disagree" {
    lbt_need jq
    printf '[req]\ndistinguished_name=dn\nx509_extensions=v3\nprompt=no\n[dn]\nCN=odd\n[v3]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=digitalSignature\n' > odd.cnf
    openssl req -x509 -newkey rsa:2048 -nodes -keyout odd.key -out odd.crt -config odd.cnf -days 365 2>/dev/null
    run "$SK_TOOL" inspect odd.crt --json
    echo "$output" | jq -e '.findings[] | select(.id=="keys.inspect.ca_flag_inconsistent")' >/dev/null
    run "$SK_TOOL" inspect "$SK_CERTS/c2048.pem" --json
    if echo "$output" | jq -e '.findings[] | select(.id=="keys.inspect.ca_flag_inconsistent")' >/dev/null; then echo "this must not match: echo $output | jq -e '.findings[] | select(.id==keys.insp"; return 1; fi
}

@test "inspect recognizes the tool's own encrypted key without a terminal, and reads its size with --passphrase" {
    lbt_need jq
    sk_secret "$BATS_TEST_TMPDIR/pp"
    "$SK_TOOL" generate --type db --output k/db --passphrase "file:$BATS_TEST_TMPDIR/pp"
    run "$SK_TOOL" inspect k/db.key --json < /dev/null
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.inspect.encrypted_private_key")' >/dev/null
    run --separate-stderr "$SK_TOOL" inspect k/db.key --passphrase "file:$BATS_TEST_TMPDIR/pp" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="keys.inspect.private_key") | .context.size == 2048' >/dev/null
}

@test "rotate puts its serial file in the rotation directory, not beside the parent certificate" {
    sk_secret "$BATS_TEST_TMPDIR/pp"
    mkdir par; cp "$SK_CERTS/k2048.key" par/kek.key; cp "$SK_CERTS/c2048.pem" par/kek.crt
    cp "$SK_CERTS/k2048.key" old.key; cp "$SK_CERTS/c2048.pem" old.crt
    run "$SK_TOOL" rotate db --old-key old.key --old-cert old.crt --parent-key par/kek.key --parent-cert par/kek.crt \
        --output-dir rot --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ "$(stat -c %a rot)" = 700 ]
    [ -z "$(ls par | grep -v -e '^kek.key$' -e '^kek.crt$')" ]
    # OpenSSL 3.0 takes a random serial and writes no serial file.
    [[ "$(openssl version)" == "OpenSSL 3.0."* ]] || [ -e rot/db.parent.srl ]
    openssl pkey -in rot/db.new.key -passin "file:$BATS_TEST_TMPDIR/pp" -noout
}
