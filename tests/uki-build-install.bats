#!/usr/bin/env bats
# lamboot-uki-build install: a signed UKI for a kernel is built, signed and
# placed on the ESP, older ones are pruned without touching the running
# kernel's, and every refusal leaves the ESP byte for byte as it was. The
# fixture system and ESP are in the scratch folder; signing uses throwaway
# keys and the real sbsign and sbverify on synthetic stubs.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers
load support/noseek-efivars

setup() {
    lbt_need objcopy
    lbt_need sbsign openssl
    lbt_need python3
    uki_setup
    uki_root
    uki_keys
    SIGN=(--key "$BATS_TEST_TMPDIR/db.key" --cert "$BATS_TEST_TMPDIR/db.crt")
    UKI_NAME() { printf '%s/EFI/Linux/%s-%s.efi' "$ESP" "$UKI_MID" "$1"; }
}

@test "a kernel update: the UKI is built, signed and placed under the machine-id name, the old ones kept" {
    uki_running 6.8.10-amd64
    uki_add_kernel 6.8.10-amd64; uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.10-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    [ -f "$(UKI_NAME 6.8.12-amd64)" ]
    [ -f "$(UKI_NAME 6.8.10-amd64)" ]
    sbverify --cert "$BATS_TEST_TMPDIR/db.crt" "$(UKI_NAME 6.8.12-amd64)"
    run "$UKI_TOOL" inspect "$(UKI_NAME 6.8.12-amd64)"
    [[ "$output" == *".initrd"* && "$output" == *"Kernel version: 6.8.12-amd64"* && "$output" == *"root=UUID=aaaa ro quiet"* ]]
    # nothing is left behind on the ESP
    [ -z "$(find "$ESP" -name '.*lamboot-tmp*' -o -name '*.part.*')" ]
}

@test "pruning keeps the newest N and never the running kernel's image or the one just installed" {
    uki_running 6.8.10-amd64
    for v in 6.8.10-amd64 6.8.11-amd64 6.8.12-amd64 6.8.13-amd64; do uki_add_kernel "$v"; done
    for v in 6.8.10-amd64 6.8.11-amd64 6.8.12-amd64 6.8.13-amd64; do
        run "$DRV" install --kernel "$v" "${UKI_ARGS[@]}" --keep 1
        [ "$status" -eq 0 ]
    done
    [ -f "$(UKI_NAME 6.8.13-amd64)" ]
    [ -f "$(UKI_NAME 6.8.10-amd64)" ]
    [ ! -e "$(UKI_NAME 6.8.11-amd64)" ]
    [ ! -e "$(UKI_NAME 6.8.12-amd64)" ]
    # what was pruned was saved first
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name "$UKI_MID-6.8.12-amd64.efi" -path '*files*')" ]
}

@test "pruning leaves other boot files alone: a vendor directory, mkinitcpio's own UKI, the loader's files" {
    uki_running 6.8.12-amd64
    mkdir -p "$ESP/EFI/debian" "$ESP/loader"
    printf 'shim' > "$ESP/EFI/debian/shimx64.efi"; printf 'grub' > "$ESP/EFI/debian/grubx64.efi"
    printf 'uki' > "$ESP/EFI/Linux/arch-linux.efi"; printf 'timeout 3\n' > "$ESP/loader/loader.conf"
    uki_add_kernel 6.8.11-amd64; uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.11-amd64 "${UKI_ARGS[@]}" --keep 1
    before=$(uki_esp_listing | grep -v "$UKI_MID")
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --keep 1
    [ "$status" -eq 0 ]
    [ "$before" = "$(uki_esp_listing | grep -v "$UKI_MID")" ]
}

@test "no initramfs: install refuses with exit 4, names what it looked at, and the ESP is byte for byte unchanged" {
    uki_add_kernel 6.8.12-amd64 noinitrd
    printf 'old' > "$(UKI_NAME 6.8.10-amd64)"
    before=$(uki_esp_listing)
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --json
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.initrd.missing") | .message | contains("initrd.img-6.8.12-amd64")' >/dev/null
    [ "$before" = "$(uki_esp_listing)" ]
    [ ! -e "$STAGE/$UKI_MID-6.8.12-amd64.efi" ]
}

@test "an initramfs of a few bytes is refused as truncated; --initrd names one explicitly" {
    uki_add_kernel 6.8.12-amd64 noinitrd
    printf 'tiny' > "$ROOT/boot/initrd.img-6.8.12-amd64"
    before=$(uki_esp_listing)
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    [[ "$output" == *"too small for an initramfs"* ]]
    [ "$before" = "$(uki_esp_listing)" ]
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --initrd "$ROOT/boot/initrd.img-6.8.12-amd64"
    [ "$status" -eq 0 ]
}

@test "--no-initrd is the explicit way to install a kernel that needs none" {
    uki_add_kernel 6.8.12-amd64 noinitrd
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --no-initrd
    [ "$status" -eq 0 ]
    [ -f "$(UKI_NAME 6.8.12-amd64)" ]
}

@test "an image that lacks .initrd is refused at install and the working one stays" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    uki_add_kernel 6.8.13-amd64 noinitrd
    "$DRV" build "$BATS_TEST_TMPDIR/noinit.efi" --kernel "$ROOT/boot/vmlinuz-6.8.13-amd64" --uname 6.8.13-amd64 --no-initrd --root "$ROOT" --backend objcopy
    before=$(uki_esp_listing)
    run "$DRV" install "$BATS_TEST_TMPDIR/noinit.efi" "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    [[ "$output" == *"no .initrd section"* ]]
    [ "$before" = "$(uki_esp_listing)" ]
    # a rebuilt image of the same name that is broken doesn't replace the good one either
    cp "$BATS_TEST_TMPDIR/noinit.efi" "$BATS_TEST_TMPDIR/x.efi"
    run "$DRV" install "$BATS_TEST_TMPDIR/x.efi" "${UKI_ARGS[@]}" --name "$UKI_MID-6.8.12-amd64"
    [ "$status" -eq 4 ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "Secure Boot enforcing: an unsigned UKI is refused with exit 4 and the ESP is unchanged; a signed one installs" {
    uki_secure_boot 1
    uki_add_kernel 6.8.12-amd64
    before=$(uki_esp_listing)
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    [[ "$output" == *"Refusing to install an unsigned UKI while Secure Boot is enforcing"* ]]
    [ "$before" = "$(uki_esp_listing)" ]
    "$DRV" build "$BATS_TEST_TMPDIR/u.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    run "$DRV" install "$BATS_TEST_TMPDIR/u.efi" "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    [ "$before" = "$(uki_esp_listing)" ]
    sbsign --key "$BATS_TEST_TMPDIR/db.key" --cert "$BATS_TEST_TMPDIR/db.crt" --output "$BATS_TEST_TMPDIR/s.efi" "$BATS_TEST_TMPDIR/u.efi"
    run "$DRV" install "$BATS_TEST_TMPDIR/s.efi" "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ] || [ "$status" -eq 3 ]
}

@test "Secure Boot off: an unsigned UKI installs, and a second identical install is exit 3" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    before=$(uki_esp_listing)
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 3 ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "a failing objcopy or sbsign leaves the ESP byte for byte as it was" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    uki_add_kernel 6.8.13-amd64
    before=$(uki_esp_listing)
    uki_stub_on_path sbsign 'exit 1'
    run "$DRV" install --kernel 6.8.13-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -ne 0 ]
    [ "$before" = "$(uki_esp_listing)" ]
    rm "$BATS_TEST_TMPDIR/bin/sbsign"
    uki_stub_on_path objcopy 'exit 1'
    run "$DRV" install --kernel 6.8.13-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}" --force
    [ "$status" -ne 0 ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "a signature that doesn't verify against the certificate is refused and nothing is installed" {
    uki_add_kernel 6.8.12-amd64
    before=$(uki_esp_listing)
    uki_stub_on_path sbsign 'out=; while [ $# -gt 0 ]; do [ "$1" = --output ] && out=$2; shift; done; : > "$out"'
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 4 ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "a full ESP is refused with the numbers, before anything is written" {
    uki_add_kernel 6.8.12-amd64
    before=$(uki_esp_listing)
    uki_stub_on_path df 'printf "Filesystem 1-blocks Used Available Capacity Mounted\n/dev/x 1000 900 100 90%% /esp\n"'
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --json
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.no_space") | .context.free == 100' >/dev/null
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "a copy that fails halfway removes its temporary file and changes nothing" {
    uki_add_kernel 6.8.12-amd64
    before=$(uki_esp_listing)
    uki_stub_on_path cp 'for a in "$@"; do last=$a; done; printf partial > "$last"; exit 1'
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -ne 0 ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "--dry-run plans the install and writes nothing, not even the staging directory" {
    uki_add_kernel 6.8.12-amd64
    before=$(uki_esp_listing)
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"would put $UKI_MID-6.8.12-amd64.efi"* ]]
    [ "$before" = "$(uki_esp_listing)" ]
    [ ! -e "$STAGE" ]
}

@test "the Arch UKI-only layout: the ESP is /boot, mkinitcpio's arch-linux.efi stays, the initramfs is found by pkgbase" {
    uki_running 7.3.10-arch1-1
    mkdir -p "$ROOT/usr/lib/modules/7.3.10-arch1-1"
    truncate -s 1M "$ROOT/usr/lib/modules/7.3.10-arch1-1/vmlinuz"; printf 'linux\n' > "$ROOT/usr/lib/modules/7.3.10-arch1-1/pkgbase"
    head -c 131072 /dev/urandom > "$ROOT/boot/initramfs-linux.img"
    printf 'mkinitcpio-uki' > "$ESP/EFI/Linux/arch-linux.efi"
    run "$DRV" install --kernel 7.3.10-arch1-1 "${UKI_ARGS[@]}" --keep 1
    [ "$status" -eq 0 ]
    [ "$(cat "$ESP/EFI/Linux/arch-linux.efi")" = mkinitcpio-uki ]
    [ -f "$(UKI_NAME 7.3.10-arch1-1)" ]
}

@test "Fedora with systemd-boot: kernel and initramfs are read from MACHINE-ID/VERSION on the ESP" {
    mkdir -p "$ESP/$UKI_MID/7.2.11-300.fc45.x86_64"
    truncate -s 1M "$ESP/$UKI_MID/7.2.11-300.fc45.x86_64/linux"
    head -c 131072 /dev/urandom > "$ESP/$UKI_MID/7.2.11-300.fc45.x86_64/initrd"
    mkdir -p "$ESP/loader/entries"; printf 'title Fedora\n' > "$ESP/loader/entries/e.conf"
    run "$DRV" install --kernel 7.2.11-300.fc45.x86_64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    [ -f "$(UKI_NAME 7.2.11-300.fc45.x86_64)" ]
    [ "$(cat "$ESP/loader/entries/e.conf")" = "title Fedora" ]
}

@test "an encrypted key signs with --passphrase file:, a world-readable passphrase file exits 4, and no terminal is exit 7" {
    uki_add_kernel 6.8.12-amd64
    openssl genrsa -aes256 -passout pass:lbt-pass-1 -out "$BATS_TEST_TMPDIR/enc.key" 2048 2>/dev/null
    openssl req -x509 -new -key "$BATS_TEST_TMPDIR/enc.key" -passin pass:lbt-pass-1 -out "$BATS_TEST_TMPDIR/enc.crt" -subj /CN=lbt-enc -days 2
    printf 'lbt-pass-1\n' > "$BATS_TEST_TMPDIR/pass"; chmod 0644 "$BATS_TEST_TMPDIR/pass"
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --passphrase "file:$BATS_TEST_TMPDIR/pass"
    [ "$status" -eq 4 ]
    chmod 0600 "$BATS_TEST_TMPDIR/pass"
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --passphrase "file:$BATS_TEST_TMPDIR/pass"
    [ "$status" -eq 0 ]
    sbverify --cert "$BATS_TEST_TMPDIR/enc.crt" "$(UKI_NAME 6.8.12-amd64)"
    [[ "$output" != *lbt-pass-1* ]]
    # no decrypted key survives the run
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.key' 2>/dev/null)" ]
    rm "$(UKI_NAME 6.8.12-amd64)"
    # --force makes it sign again; the signed copy of the earlier run is reused otherwise
    run setsid "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --force < /dev/null
    [ "$status" -eq 7 ]
}

@test "the configuration file names the key, the certificate and the passphrase source; a group-writable one is refused" {
    uki_add_kernel 6.8.12-amd64
    printf '# signing for kernel updates\nkey = %s\ncert = %s\nkeep = 2\n' "$BATS_TEST_TMPDIR/db.key" "$BATS_TEST_TMPDIR/db.crt" > "$BATS_TEST_TMPDIR/uki.conf"
    chmod 0644 "$BATS_TEST_TMPDIR/uki.conf"
    run "$DRV" install --kernel 6.8.12-amd64 --root "$ROOT" --esp "$ESP" --stage-dir "$STAGE" --backend objcopy --config "$BATS_TEST_TMPDIR/uki.conf"
    [ "$status" -eq 0 ]
    sbverify --cert "$BATS_TEST_TMPDIR/db.crt" "$(UKI_NAME 6.8.12-amd64)"
    chmod 0666 "$BATS_TEST_TMPDIR/uki.conf"
    run "$DRV" install --kernel 6.8.12-amd64 --root "$ROOT" --esp "$ESP" --stage-dir "$STAGE" --backend objcopy --config "$BATS_TEST_TMPDIR/uki.conf"
    [ "$status" -eq 4 ]
    [[ "$output" == *"writable by other users"* ]]
}

@test "--engine and --key-uri reach sbsign unchanged and no key file is needed (pass-through, not lab-verified)" {
    uki_add_kernel 6.8.12-amd64
    "$DRV" build "$BATS_TEST_TMPDIR/u.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    uki_stub_on_path sbsign 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/sbsign.argv"; out=; while [ $# -gt 0 ]; do [ "$1" = --output ] && out=$2; shift; done; : > "$out"'
    run "$DRV" sign "$BATS_TEST_TMPDIR/u.efi" --engine pkcs11 --key-uri 'pkcs11:token=lbt;object=db' --cert "$BATS_TEST_TMPDIR/db.crt" --output "$BATS_TEST_TMPDIR/o.efi"
    [ "$status" -eq 0 ]
    [ "$(awk 'NR <= 5' "$BATS_TEST_TMPDIR/sbsign.argv" | paste -sd'|')" = "--engine|pkcs11|--key|pkcs11:token=lbt;object=db|--cert" ]
    [ "$(awk 'NR == 6' "$BATS_TEST_TMPDIR/sbsign.argv")" = "$BATS_TEST_TMPDIR/db.crt" ]
    run "$DRV" sign "$BATS_TEST_TMPDIR/u.efi" --engine pkcs11 --cert "$BATS_TEST_TMPDIR/db.crt"
    [ "$status" -eq 1 ]
    run "$DRV" sign "$BATS_TEST_TMPDIR/u.efi" --key-uri 'pkcs11:x' --key "$BATS_TEST_TMPDIR/db.key" --cert "$BATS_TEST_TMPDIR/db.crt"
    [ "$status" -eq 1 ]
}

@test "remove takes a kernel's image after a backup, and never the running kernel's" {
    uki_running 6.8.12-amd64
    printf 'a' > "$(UKI_NAME 6.8.10-amd64)"; printf 'b' > "$(UKI_NAME 6.8.12-amd64)"
    run "$DRV" remove --kernel 6.8.10-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    [ ! -e "$(UKI_NAME 6.8.10-amd64)" ]
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name "$UKI_MID-6.8.10-amd64.efi" -path '*files*')" ]
    before=$(uki_esp_listing)
    run "$DRV" remove --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    [ "$before" = "$(uki_esp_listing)" ]
    run "$DRV" remove --kernel 6.8.9-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 3 ]
}

@test "install, remove and install-hook refuse a normal user with exit 7 before writing" {
    run "$UKI_TOOL" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 7 ]
    run "$UKI_TOOL" remove --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 7 ]
    run "$UKI_TOOL" install-hook --family debian
    [ "$status" -eq 7 ]
}

@test "with Secure Boot enforcing the signer is compared with the firmware's db: a db key passes, a stranger is a warning, a MOK is for shim" {
    lbt_need virt-fw-sigdb
    uki_secure_boot 1
    uki_add_kernel 6.8.12-amd64
    openssl x509 -in "$BATS_TEST_TMPDIR/db.crt" -out "$BATS_TEST_TMPDIR/db.pem"
    virt-fw-sigdb --add-cert 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/db.pem" -o "$BATS_TEST_TMPDIR/db.esl" >/dev/null
    { printf '\x07\x00\x00\x00'; cat "$BATS_TEST_TMPDIR/db.esl"; } > "$BATS_TEST_TMPDIR/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f"
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.signer_trusted") | .title | contains("firmware'"'"'s db")' >/dev/null
    # a key that isn't in db
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/other.key" -out "$BATS_TEST_TMPDIR/other.crt" -subj /CN=other -days 2 2>/dev/null
    uki_add_kernel 6.8.13-amd64
    run --separate-stderr "$DRV" install --kernel 6.8.13-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/other.key" --cert "$BATS_TEST_TMPDIR/other.crt" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.signer_not_in_db") | .message | contains("Compared with 1 certificate")' >/dev/null
    # the same key, enrolled as a MOK
    uki_add_kernel 6.8.14-amd64
    fp=$(openssl x509 -in "$BATS_TEST_TMPDIR/other.crt" -noout -fingerprint -sha1 | sed 's/^.*=//' | tr 'A-F' 'a-f')
    uki_stub_on_path mokutil 'case "$1" in --list-enrolled) printf "[key 1]\nSHA1 Fingerprint: '"$fp"'\n" ;; --list-new) echo "MokNew is empty" ;; --test-key) echo "$2 is already enrolled" ;; esac; exit 0'
    run --separate-stderr "$DRV" install --kernel 6.8.14-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/other.key" --cert "$BATS_TEST_TMPDIR/other.crt" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.signer_trusted") | .title | contains("MOK")' >/dev/null
}

@test "a hook that runs on every package operation doesn't rebuild or re-sign unchanged inputs: exit 3, sbsign never called" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    before=$(uki_esp_listing)
    uki_stub_on_path sbsign 'echo called >> "'"$BATS_TEST_TMPDIR"'/sbsign.calls"; exit 1'
    uki_stub_on_path objcopy 'echo called >> "'"$BATS_TEST_TMPDIR"'/objcopy.calls"; exit 1'
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 3 ]
    [ ! -e "$BATS_TEST_TMPDIR/sbsign.calls" ] && [ ! -e "$BATS_TEST_TMPDIR/objcopy.calls" ]
    [ "$before" = "$(uki_esp_listing)" ]
}

@test "the firmware's db is read where the variable files can't seek" {
    lbt_need virt-fw-sigdb
    uki_secure_boot 1
    uki_add_kernel 6.8.12-amd64
    openssl x509 -in "$BATS_TEST_TMPDIR/db.crt" -out "$BATS_TEST_TMPDIR/db.pem"
    virt-fw-sigdb --add-cert 4c414d42-4f4f-5400-0000-000000000001 "$BATS_TEST_TMPDIR/db.pem" -o "$BATS_TEST_TMPDIR/db.esl" >/dev/null
    { printf '\x07\x00\x00\x00'; cat "$BATS_TEST_TMPDIR/db.esl"; } > "$BATS_TEST_TMPDIR/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f"
    lbt_noseek_efivars
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.signer_trusted") | .title | contains("firmware'"'"'s db")' >/dev/null
}
