#!/usr/bin/env bats
# lamboot-uki-build inspect, verify and sign work on a UKI inside an
# unmounted disk's ESP (the offline forms of document 09 X3), refuse paths
# that leave the ESP, and survive hostile input. offline_setup, which needs
# root, a disk and mounts, is replaced by a function that points the tool at a
# fixture ESP directory.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    lbt_need python3
    uki_setup
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP/EFI/Linux"
    uki_stub s 0x140000000
    cp "$BATS_TEST_TMPDIR/s.efi" "$ESP/EFI/Linux/linux.efi"
    : > "$BATS_TEST_TMPDIR/disk.img"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ESP='$ESP'; LAMBOOT_OFFLINE_ROOT=''; echo "offline_setup \$1" >> '$BATS_TEST_TMPDIR/offline.log'; }
OVR
    uki_driver "$BATS_TEST_TMPDIR/overrides.sh"
}

@test "inspect --offline reads a UKI by its path inside the ESP" {
    lbt_need jq
    run "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/linux.efi --offline "$BATS_TEST_TMPDIR/disk.img" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.inspect.header") | .context.sections == 6' >/dev/null
    grep -qx "offline_setup $BATS_TEST_TMPDIR/disk.img" "$BATS_TEST_TMPDIR/offline.log"
}

@test "an offline path that climbs out of the ESP, or leaves it by a symlink, is refused" {
    ln -s /etc/os-release "$ESP/EFI/Linux/escape.efi"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/../../../etc/passwd --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 4 ]
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/escape.efi --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"resolves outside"* ]]
}

@test "--offline with a missing disk is exit 4 with one line, and build has no offline form (exit 6)" {
    run --separate-stderr "$UKI_TOOL" inspect /EFI/Linux/linux.efi --offline /var/tmp/lbtools-w4-no-such-disk
    [ "$status" -eq 4 ]
    [ "$(printf '%s\n' "$stderr" | grep -c .)" -eq 1 ]
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/o.efi" --kernel /nonexistent --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"lamboot-uki-build build has no offline form"* ]]
}

@test "verify --offline checks the ESP's file against a host certificate" {
    lbt_need sbsign openssl
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    sbsign --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --output "$ESP/EFI/Linux/signed.efi" "$ESP/EFI/Linux/linux.efi"
    run "$BATS_TEST_TMPDIR/uki-driver" verify /EFI/Linux/signed.efi --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 0 ]
    run "$BATS_TEST_TMPDIR/uki-driver" verify /EFI/Linux/linux.efi --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 2 ]
}

@test "sign --offline signs in place on the writable ESP, with a backup of the original" {
    lbt_need sbsign openssl
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    printf '%s\n' '#!/bin/bash' 'echo "mount $*" >> "'"$BATS_TEST_TMPDIR"'/mount.log"' > "$BATS_TEST_TMPDIR/mount"
    chmod +x "$BATS_TEST_TMPDIR/mount"; PATH="$BATS_TEST_TMPDIR:$PATH"
    before=$(sha256sum < "$ESP/EFI/Linux/linux.efi")
    run "$BATS_TEST_TMPDIR/uki-driver" sign /EFI/Linux/linux.efi --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/mount.log" ]
    [ "$before" != "$(sha256sum < "$ESP/EFI/Linux/linux.efi")" ]
    sbverify --cert "$BATS_TEST_TMPDIR/k.crt" "$ESP/EFI/Linux/linux.efi"
    saved=$(find "$LAMBOOT_BACKUP_ROOT" -name linux.efi -path '*files*')
    [ "$before" = "$(sha256sum < "$saved")" ]
}

@test "inspect gives up at once on a PE with 65535 sections in a 100-byte file (T1-31)" {
    python3 - "$BATS_TEST_TMPDIR/hostile.efi" <<'PY'
import struct, sys
b = bytearray(100)
b[0:2] = b"MZ"; struct.pack_into("<I", b, 0x3C, 0x40)
b[0x40:0x44] = b"PE\0\0"; struct.pack_into("<HHIIIHH", b, 0x44, 0x8664, 65535, 0, 0, 0, 0xF0, 0x22)
open(sys.argv[1], "wb").write(bytes(b))
PY
    SECONDS=0
    run --separate-stderr timeout 10 "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/hostile.efi"
    [ "$SECONDS" -lt 5 ]
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"runs past the end"* ]]
}

@test "inspect of a truncated PE header prints an error, never invalid JSON" {
    lbt_need jq
    head -c 100 "$BATS_TEST_TMPDIR/s.efi" > "$BATS_TEST_TMPDIR/trunc.efi"
    run --separate-stderr "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/trunc.efi" --json
    [ "$status" -ne 0 ]
    [ -z "$output" ] || echo "$output" | jq -e . >/dev/null
}

@test "inspect reads a section table with od once (a large file's table costs one read)" {
    uki_kernel k1 1M
    printf 'ID=x\n' > "$BATS_TEST_TMPDIR/osrel"
    "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    uki_stub_on_path od 'echo "$*" >> "'"$BATS_TEST_TMPDIR"'/od.calls"; exec /usr/bin/od "$@"'
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/a.efi"
    [ "$status" -eq 0 ]
    [ "$(wc -l < "$BATS_TEST_TMPDIR/od.calls")" -le 8 ]
}

@test "verify of a file that fails the signature check exits 2 with a remediation" {
    lbt_need sbverify openssl
    lbt_need jq
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    run "$UKI_TOOL" verify "$BATS_TEST_TMPDIR/s.efi" --cert "$BATS_TEST_TMPDIR/k.crt" --json
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.verify.fail") | .remediation.doc_url | endswith("/ukibuild.verify.fail/")' >/dev/null
}

@test "a trailing value flag exits 1 and a bare -- is accepted" {
    run "$UKI_TOOL" build --kernel
    [ "$status" -eq 1 ]
    run "$UKI_TOOL" inspect -- "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 0 ]
}
