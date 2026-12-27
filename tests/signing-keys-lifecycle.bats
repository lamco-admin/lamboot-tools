#!/usr/bin/env bats
# lamboot-signing-keys, the Secure Boot lifecycle (WP12): key sets and their
# directories (S1), export of public material only (S2), enroll (S3), the
# encrypted backup (S5), unattended and engine signing (S6, S7), SBAT (S8) and
# the MOK wizard (S10). Throwaway keys, stubs on PATH that record every call,
# and nothing outside the scratch folder.

bats_require_minimum_version 1.5.0
load fixtures/small/signing-harness/helpers

teardown() { sk_teardown; }

setup() {
    lbt_need openssl
    sk_setup
    export LBT_ARGS="$BATS_TEST_TMPDIR/argv"
    : > "$LBT_ARGS"
    printf 'require_root() { :; }\n' > "$BATS_TEST_TMPDIR/overrides.sh"
    sk_driver "$BATS_TEST_TMPDIR/overrides.sh"
    DRV="$BATS_TEST_TMPDIR/sk-driver"
    sk_secret "$BATS_TEST_TMPDIR/pp" lbt-pass
}

# mkkeys DIR [enc]: PK, KEK and db, 2048-bit, each with .key .crt .der; enc encrypts the keys with lbt-pass.
mkkeys() {
    local d="$1" n
    mkdir -p "$d"; chmod 0700 "$d"
    for n in PK KEK db; do
        if [ "${2:-}" = enc ]; then
            openssl req -x509 -newkey rsa:2048 -keyout "$d/$n.key" -out "$d/$n.crt" -subj "/CN=lbt $n" -days 2 -passout pass:lbt-pass 2>/dev/null
        else
            openssl req -x509 -newkey rsa:2048 -nodes -keyout "$d/$n.key" -out "$d/$n.crt" -subj "/CN=lbt $n" -days 2 2>/dev/null
        fi
        chmod 0600 "$d/$n.key"
        openssl x509 -in "$d/$n.crt" -outform DER -out "$d/$n.der"
    done
}

# S1 ──────────────────────────────────────────────────────────────────────

@test "--org puts O= in the subject of a generated key and of every key of a set" {
    run "$SK_TOOL" generate --type db --org "Acme Corp" --cn "Acme Boot" --output db --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    openssl x509 -in db.crt -noout -subject | grep -q 'O *= *Acme Corp'
    openssl x509 -in db.crt -noout -subject | grep -q 'CN *= *Acme Boot'
    mkdir -p set; chmod 0700 set
    run "$SK_TOOL" generate-hierarchy --org Acme --output-dir set --passphrase file:"$BATS_TEST_TMPDIR/pw"/ 2>/dev/null || true
    mkdir -p "$BATS_TEST_TMPDIR/pw"; for n in pk kek db; do sk_secret "$BATS_TEST_TMPDIR/pw/$n.pass"; done
    run "$SK_TOOL" generate --set --org Acme --output-dir set --passphrase "file:$BATS_TEST_TMPDIR/pw/"
    [ "$status" -eq 0 ]
    for n in PK KEK db; do openssl x509 -in "set/$n.crt" -noout -subject | grep -q 'O *= *Acme'; done
    [ "$(stat -c %a set/PK.key)" = 600 ]
}

@test "generate --output-dir writes TYPE.key, TYPE.crt and TYPE.der there, and a 0755 key directory exits 4" {
    mkdir -p kd; chmod 0755 kd
    run "$SK_TOOL" generate --type db --output-dir kd --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    [ ! -e kd/db.key ]
    chmod 0700 kd
    run "$SK_TOOL" generate --type db --output-dir kd --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ -f kd/db.key ] && [ -f kd/db.crt ] && [ -f kd/db.der ]
    chmod 0755 kd
    run "$SK_TOOL" generate-hierarchy --output-dir kd --passphrase file:"$BATS_TEST_TMPDIR/nope"/
    [ "$status" -eq 4 ]
    [[ "$output" == *"open to other users"* ]]
}

# S2 ──────────────────────────────────────────────────────────────────────

@test "export writes DER, PEM and ESL for every type, with a manifest that checks out and no private key anywhere" {
    lbt_need virt-fw-sigdb
    mkkeys keys
    run "$SK_TOOL" export --keys-dir keys --output-dir out
    [ "$status" -eq 0 ]
    for n in PK KEK db; do [ -f "out/$n.der" ] && [ -f "out/$n.pem" ] && [ -f "out/$n.esl" ]; done
    (cd out && sha256sum -c SHA256SUMS >/dev/null)
    [ -z "$(find out -name '*.key')" ]
    [ -z "$(grep -rIl 'PRIVATE KEY' out || true)" ]
    # the key files' bytes appear nowhere in the export
    key_body=$(sed -n 2p keys/PK.key)
    if grep -rqF "$key_body" out; then echo "this must not match: grep -rqF $key_body out"; return 1; fi
    virt-fw-sigdb -i out/db.esl -p | grep -q 'lbt db'
    cmp <(openssl x509 -in keys/db.crt -outform DER) out/db.der
}

@test "export of one type, in one format, through the firmware's alias, and --dry-run writes nothing" {
    mkkeys keys
    run "$SK_TOOL" export-for-firmware --keys-dir keys --output-dir out --type db --format der
    [ "$status" -eq 0 ]
    [ "$(ls out | LC_ALL=C sort | paste -sd' ')" = "SHA256SUMS db.der" ]
    # The default export includes the signature-list form, which virt-fw-sigdb writes.
    if command -v virt-fw-sigdb >/dev/null 2>&1; then
        run "$SK_TOOL" export --keys-dir keys --output-dir out2 --dry-run
        [ "$status" -eq 0 ]
        [ ! -e out2 ]
    fi
    run "$SK_TOOL" export --keys-dir keys --output-dir out --type db --format der
    [ "$status" -eq 4 ]
    run "$SK_TOOL" export --keys-dir keys --output-dir out --type db --format der --force
    [ "$status" -eq 0 ]
    [ -n "$(ls out/db.der.* 2>/dev/null)" ]
    run "$SK_TOOL" export --keys-dir keys --output-dir out3 --format wav
    [ "$status" -eq 1 ]
}

@test "export refuses a certificate file that holds a private key, and writes nothing" {
    mkkeys keys
    cat keys/db.key >> keys/db.crt
    run "$SK_TOOL" export --keys-dir keys --output-dir out --type db --format pem
    [ "$status" -eq 4 ]
    [[ "$output" == *"holds a private key"* ]]
    [ ! -e out ]
}

@test "export --format auth signs with the key above in the chain, unlocked in the private directory, and no key lands in the export" {
    lbt_need virt-fw-sigdb
    mkkeys keys enc
    sk_stub sign-efi-sig-list 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/sign.argv"; head -c 3 "$2" > "'"$BATS_TEST_TMPDIR"'/key.head"; printf auth > "${@: -1}"'
    run "$DRV" export --keys-dir keys --output-dir out --type db --format auth --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ -f out/db.auth ]
    [ "$(awk 'NR == 3' "$BATS_TEST_TMPDIR/sign.argv")" = "-c" ]
    [ "$(awk 'NR == 4' "$BATS_TEST_TMPDIR/sign.argv")" = "keys/KEK.crt" ]
    [ "$(awk 'NR == 5' "$BATS_TEST_TMPDIR/sign.argv")" = "db" ]
    [ "$(head -c 3 "$BATS_TEST_TMPDIR/key.head")" = "---" ]
    [ -z "$(find out -name '*.key')" ]
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.key' 2>/dev/null)" ]
    # a missing signer says which key
    rm keys/KEK.key
    run "$DRV" export --keys-dir keys --output-dir out2 --type db --format auth --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    [[ "$output" == *"KEK.key and KEK.crt must be in"* ]]
}

# S3 ──────────────────────────────────────────────────────────────────────

@test "enroll CERT --dry-run plans what mok-enroll plans, and enroll --setup-mode is refused with exit 6 and touches nothing" {
    mkkeys keys
    sk_stub mokutil 'echo "mokutil $*" >> "'"$BATS_TEST_TMPDIR"'/mokutil.log"'
    sk_stub virt-fw-vars 'echo "virt-fw-vars $*" >> "'"$BATS_TEST_TMPDIR"'/mokutil.log"'
    run "$DRV" enroll keys/db.der --dry-run
    [ "$status" -eq 0 ]
    a="$output"
    run "$DRV" mok-enroll keys/db.der --dry-run
    [ "$a" = "$output" ]
    run "$DRV" enroll keys/db.der --setup-mode
    [ "$status" -eq 6 ]
    [[ "$output" == *"0.12.0"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/mokutil.log" ]
    run "$DRV" enroll keys/db.der
    [ "$status" -eq 0 ]
    [ "$(grep -v -e --list -e --test-key "$BATS_TEST_TMPDIR/mokutil.log")" = "mokutil --import keys/db.der" ]
}

# S5 ──────────────────────────────────────────────────────────────────────

@test "backup then restore-backup returns the same bytes; the archive is 0600 and a wrong passphrase is exit 1" {
    lbt_need gpg
    mkkeys keys enc
    run "$SK_TOOL" backup --keys-dir keys --output keys.tar.gpg --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ "$(stat -c %a keys.tar.gpg)" = 600 ]
    (sha256sum -c keys.tar.gpg.sha256 >/dev/null)
    if grep -q 'PRIVATE KEY' keys.tar.gpg; then echo "this must not match: grep -q 'PRIVATE KEY' keys.tar.gpg"; return 1; fi
    run "$SK_TOOL" backup --keys-dir keys --output keys.tar.gpg --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    sk_secret "$BATS_TEST_TMPDIR/wrong" not-the-passphrase
    run "$SK_TOOL" restore-backup keys.tar.gpg --keys-dir back --passphrase "file:$BATS_TEST_TMPDIR/wrong"
    [ "$status" -eq 1 ]
    [ ! -e back/PK.key ]
    run "$SK_TOOL" restore-backup keys.tar.gpg --keys-dir back --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    diff -r keys back
    [ "$(stat -c %a back)" = 700 ] && [ "$(stat -c %a back/db.key)" = 600 ]
    run "$SK_TOOL" restore-backup keys.tar.gpg --keys-dir back --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    run "$SK_TOOL" restore-backup keys.tar.gpg --keys-dir back --passphrase "file:$BATS_TEST_TMPDIR/pp" --force
    [ "$status" -eq 0 ]
    [ -n "$(ls back/PK.key.* 2>/dev/null)" ]
}

@test "the backup passphrase reaches gpg only as a file: never in a command line, an output or the archive's directory" {
    lbt_need gpg
    mkkeys keys
    sk_secret "$BATS_TEST_TMPDIR/canary" lbt-canary-passphrase-7731
    sk_stub gpg 'printf "%s\n" "$@" >> "'"$BATS_TEST_TMPDIR"'/gpg.argv"; exec /usr/bin/gpg "$@"'
    export LBT_CANARY=lbt-canary-passphrase-7731
    run "$SK_TOOL" backup --keys-dir keys --output k.gpg --passphrase "file:$BATS_TEST_TMPDIR/canary"
    [ "$status" -eq 0 ]
    if grep -q lbt-canary "$BATS_TEST_TMPDIR/gpg.argv"; then echo "this must not match: grep -q lbt-canary $BATS_TEST_TMPDIR/gpg.argv"; return 1; fi
    [[ "$output" != *lbt-canary* ]]
    run env LBT_SECRET=lbt-canary-passphrase-7731 "$SK_TOOL" backup --keys-dir keys --output k2.gpg --passphrase env:LBT_SECRET
    [ "$status" -eq 0 ]
    if grep -q lbt-canary "$BATS_TEST_TMPDIR/gpg.argv"; then echo "this must not match: grep -q lbt-canary $BATS_TEST_TMPDIR/gpg.argv"; return 1; fi
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.pass' 2>/dev/null)" ]
}

@test "restore-backup refuses an archive entry that leaves the key directory" {
    lbt_need gpg
    python3 - <<'PY'
import io, tarfile
with tarfile.open("evil.tar", "w") as t:
    data = b"x"
    info = tarfile.TarInfo("../escape.key"); info.size = 1
    t.addfile(info, io.BytesIO(data))
PY
    gpg --batch --yes --quiet --pinentry-mode loopback --passphrase-file "$BATS_TEST_TMPDIR/pp" --symmetric --cipher-algo AES256 -o evil.gpg evil.tar
    run "$SK_TOOL" restore-backup evil.gpg --keys-dir back --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 4 ]
    [ ! -e escape.key ] && [ ! -e back ]
}

# S6, S7 ──────────────────────────────────────────────────────────────────

@test "--passphrase-file is file: and the same rules apply; an unencrypted key readable by others is refused" {
    mkkeys keys enc
    head -c 2048 /dev/urandom > blob.efi
    python3 "$BATS_TEST_DIRNAME/fixtures/small/make-stub.py" bin.efi --image-base 0x140000000
    chmod 0644 "$BATS_TEST_TMPDIR/pp"
    run "$SK_TOOL" sign-binary bin.efi --key keys/db.key --cert keys/db.crt --passphrase-file "$BATS_TEST_TMPDIR/pp" --no-sbat --output o.efi
    [ "$status" -eq 4 ]
    chmod 0400 "$BATS_TEST_TMPDIR/pp"
    run "$SK_TOOL" sign-binary bin.efi --key keys/db.key --cert keys/db.crt --passphrase-file "$BATS_TEST_TMPDIR/pp" --no-sbat --output o.efi
    [ "$status" -eq 0 ]
    sbverify --cert keys/db.crt o.efi
    mkkeys plain
    chmod 0644 plain/db.key
    run "$SK_TOOL" sign-binary bin.efi --key plain/db.key --cert plain/db.crt --no-sbat --output o2.efi
    [ "$status" -eq 4 ]
    [[ "$output" == *"can be read by other users"* ]]
    chmod 0600 plain/db.key
    run "$SK_TOOL" sign-binary bin.efi --key plain/db.key --cert plain/db.crt --no-sbat --output o2.efi
    [ "$status" -eq 0 ]
    [[ "$output" == *"isn't encrypted"* ]]
}

@test "--engine and --key-uri are passed to sbsign as they are, with no key file; the two ways to name a key can't be mixed" {
    mkkeys keys
    python3 "$BATS_TEST_DIRNAME/fixtures/small/make-stub.py" bin.efi --image-base 0x140000000
    sk_stub sbsign 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/sbsign.argv"; out=; while [ $# -gt 0 ]; do [ "$1" = --output ] && out=$2; shift; done; : > "$out"'
    run "$SK_TOOL" sign-binary bin.efi --engine pkcs11 --key-uri 'pkcs11:token=lbt;object=db' --cert keys/db.crt --no-sbat --output o.efi
    [ "$status" -eq 0 ]
    [ "$(awk 'NR <= 5' "$BATS_TEST_TMPDIR/sbsign.argv" | paste -sd'|')" = "--engine|pkcs11|--key|pkcs11:token=lbt;object=db|--cert" ]
    if grep -q 'db.key' "$BATS_TEST_TMPDIR/sbsign.argv"; then echo "this must not match: grep -q 'db.key' $BATS_TEST_TMPDIR/sbsign.argv"; return 1; fi
    run "$SK_TOOL" sign-binary bin.efi --engine pkcs11 --cert keys/db.crt --no-sbat
    [ "$status" -eq 1 ]
    run "$SK_TOOL" sign-binary bin.efi --engine pkcs11 --key-uri x --key keys/db.key --cert keys/db.crt --no-sbat
    [ "$status" -eq 1 ]
    run "$SK_TOOL" sign-binary bin.efi --key-uri x --key keys/db.key --cert keys/db.crt --no-sbat
    [ "$status" -eq 1 ]
}

# S8 ──────────────────────────────────────────────────────────────────────

@test "sign-binary --sbat-file puts the file's lines in .sbat; a binary with a lower generation is refused with exit 4" {
    lbt_need objcopy sbsign
    mkkeys keys
    # a stub with no .sbat of its own, so the injection path runs
    python3 "$BATS_TEST_DIRNAME/fixtures/small/make-stub.py" bin.efi --image-base 0x140000000
    objcopy --remove-section .sbat bin.efi nosbat.efi
    printf 'sbat,1,SBAT Version,sbat,1,https://example.invalid\nlbt,1,LBT,lbt,1.0,https://example.invalid\n' > sbat1.csv
    printf 'sbat,1,SBAT Version,sbat,1,https://example.invalid\nlbt,2,LBT,lbt,1.1,https://example.invalid\n' > sbat2.csv
    run "$SK_TOOL" sign-binary nosbat.efi --key keys/db.key --cert keys/db.crt --sbat-file sbat1.csv --output s1.efi
    [ "$status" -eq 0 ]
    objcopy --dump-section .sbat=got.csv s1.efi /var/tmp/lbtools-w4b/.sink.$$ 2>/dev/null || objcopy --dump-section .sbat=got.csv s1.efi "$BATS_TEST_TMPDIR/sink"
    [ "$(tr -d '\0' < got.csv)" = "$(cat sbat1.csv)" ]
    run "$SK_TOOL" sign-binary nosbat.efi --key keys/db.key --cert keys/db.crt --sbat-file sbat1.csv --output s1b.efi
    [ "$status" -eq 0 ]
    cp s1.efi again.efi
    objcopy --remove-section .signature again.efi again2.efi 2>/dev/null || true
    sbattach --remove again.efi 2>/dev/null || true
    run "$SK_TOOL" sign-binary again.efi --key keys/db.key --cert keys/db.crt --sbat-file sbat2.csv --output s2.efi
    [ "$status" -eq 4 ]
    [[ "$output" == *"carries lbt generation 1 and the SBAT data asks for 2"* ]]
    [ ! -e s2.efi ]
}

@test "sbat-bump raises every component but the header, writes shim's revocation text, and saves the file first" {
    printf 'sbat,1,SBAT Version,sbat,1,https://example.invalid\nlbt,3,LBT,lbt,1.0,https://example.invalid\nlbt.mod,1,LBT mod,lbt.mod,1.0,x\n' > sbat.csv
    run --separate-stderr "$DRV" sbat-bump --sbat-file sbat.csv --reason "CVE-2026-0001" --level-out level.csv
    [ "$status" -eq 0 ]
    [ "$(sed -n 1p sbat.csv)" = "sbat,1,SBAT Version,sbat,1,https://example.invalid" ]
    [ "$(sed -n 2p sbat.csv)" = "lbt,4,LBT,lbt,1.0,https://example.invalid" ]
    [ "$(sed -n 3p sbat.csv)" = "lbt.mod,2,LBT mod,lbt.mod,1.0,x" ]
    [ "$(sed -n 1p level.csv | cut -d, -f1,2)" = "sbat,1" ]
    [ "$(sed -n 2,3p level.csv | paste -sd' ')" = "lbt,4 lbt.mod,2" ]
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name sbat.csv -path '*files*')" ]
    run "$DRV" sbat-bump --sbat-file sbat.csv --component lbt --level-out level2.csv
    [ "$(sed -n 2p sbat.csv | cut -d, -f2)" = 5 ]
    [ "$(sed -n 3p sbat.csv | cut -d, -f2)" = 2 ]
    run "$DRV" sbat-bump --sbat-file sbat.csv --component nope
    [ "$status" -eq 4 ]
}

# S10 ─────────────────────────────────────────────────────────────────────

@test "the wizard stages the import with no password on any command line, says what MokManager shows, and confirms after the reboot" {
    mkkeys keys
    fp=$(openssl x509 -in keys/db.der -inform DER -noout -fingerprint -sha1 | sed 's/^.*=//' | tr 'A-F' 'a-f')
    # mokutil 0.7.2: --test-key exits 0 either way; the lists hold the truth
    sk_stub mokutil 'echo "mokutil $*" >> "'"$BATS_TEST_TMPDIR"'/mokutil.log"
case "$1" in
  --test-key) if [ -e "'"$BATS_TEST_TMPDIR"'/enrolled" ]; then echo "$2 is already enrolled"; else echo "$2 is not enrolled"; fi; exit 0 ;;
  --list-enrolled) if [ -e "'"$BATS_TEST_TMPDIR"'/enrolled" ]; then printf "[key 1]\nSHA1 Fingerprint: '"$fp"'\n"; else echo "MokListRT is empty"; fi; exit 0 ;;
  --list-new) if [ -e "'"$BATS_TEST_TMPDIR"'/pending" ]; then printf "[key 1]\nSHA1 Fingerprint: '"$fp"'\n"; else echo "MokNew is empty"; fi; exit 0 ;;
  --import) touch "'"$BATS_TEST_TMPDIR"'/pending"; exit 0 ;;
esac'
    run "$DRV" mok-enrollment-wizard --cert keys/db.der
    [ "$status" -eq 0 ]
    grep -qx "mokutil --import keys/db.der" "$BATS_TEST_TMPDIR/mokutil.log"
    if grep -Eq -- '--password|--hash|--root-pw|-P ' "$BATS_TEST_TMPDIR/mokutil.log"; then echo "this must not match: grep -Eq -- '--password|--hash|--root-pw|-P ' $BATS_TEST_TM"; return 1; fi
    [[ "$output" == *"Perform MOK management"* && "$output" == *"Enroll MOK"* && "$output" == *"Continue"* && "$output" == *"Yes"* && "$output" == *"one-time password"* ]]
    # run again before the reboot: the import is pending, nothing is staged twice
    : > "$BATS_TEST_TMPDIR/mokutil.log"
    run "$DRV" mok-enrollment-wizard --cert keys/db.der
    [ "$status" -eq 2 ]
    if grep -q -- '--import' "$BATS_TEST_TMPDIR/mokutil.log"; then echo "this must not match: grep -q -- '--import' $BATS_TEST_TMPDIR/mokutil.log"; return 1; fi
    # after the reboot
    rm "$BATS_TEST_TMPDIR/pending"; touch "$BATS_TEST_TMPDIR/enrolled"
    run "$DRV" mok-enrollment-wizard --cert keys/db.der
    [ "$status" -eq 0 ]
    [[ "$output" == *"Enrolled"* ]]
    if grep -q -- '--import' "$BATS_TEST_TMPDIR/mokutil.log"; then echo "this must not match: grep -q -- '--import' $BATS_TEST_TMPDIR/mokutil.log"; return 1; fi
    run "$DRV" status --cert keys/db.der --json
    echo "$output" | jq -e '.findings[] | select(.id=="keys.status.cert_enrolled")' >/dev/null
}

@test "the wizard refuses an RSA-4096 certificate, makes a key when none exists and --yes is given, and --dry-run stages nothing" {
    sk_stub mokutil 'echo "mokutil $*" >> "'"$BATS_TEST_TMPDIR"'/mokutil.log"; P="'"$BATS_TEST_TMPDIR"'/new.list"; case "$1" in --test-key) echo "$2 is not enrolled" ;; --list-enrolled) echo "MokListRT is empty" ;; --list-new) [ -s "$P" ] && cat "$P" || echo "MokNew is empty" ;; --import) fp=$(openssl x509 -in "$2" -inform DER -noout -fingerprint -sha1); echo "SHA1 Fingerprint: ${fp#*=}" > "$P" ;; esac; exit 0'
    openssl req -x509 -newkey rsa:4096 -nodes -keyout big.key -out big.pem -subj /CN=big -days 2 2>/dev/null
    openssl x509 -in big.pem -outform DER -out big.der
    run "$DRV" mok-enrollment-wizard --cert big.der
    [ "$status" -eq 4 ]
    if grep -q -- '--import' "$BATS_TEST_TMPDIR/mokutil.log"; then echo "this must not match: grep -q -- '--import' $BATS_TEST_TMPDIR/mokutil.log"; return 1; fi
    run "$DRV" mok-enrollment-wizard --cert "$BATS_TEST_TMPDIR/work/made/db.der" --dry-run
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/work/made" ]
    run "$DRV" mok-enrollment-wizard --cert "$BATS_TEST_TMPDIR/work/made/db.der" --yes --passphrase "file:$BATS_TEST_TMPDIR/pp"
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/work/made/db.der" ]
    grep -q -- "--import $BATS_TEST_TMPDIR/work/made/db.der" "$BATS_TEST_TMPDIR/mokutil.log"
}

@test "every new subcommand refuses --offline with exit 6, and the root ones refuse a normal user with exit 7" {
    local sub
    for sub in export enroll backup restore-backup sbat-bump mok-enrollment-wizard; do
        run "$SK_TOOL" "$sub" --offline /nonexistent/disk.img
        [ "$status" -eq 6 ]
    done
    run "$SK_TOOL" enroll x.der
    [ "$status" -eq 7 ]
    run "$SK_TOOL" mok-enrollment-wizard
    [ "$status" -eq 7 ]
}
