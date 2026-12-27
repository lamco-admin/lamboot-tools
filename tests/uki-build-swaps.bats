#!/usr/bin/env bats
# lamboot-uki-build uses the shared library where it once carried its own
# copy: offline_target_check and the offline mode for every --offline form
# (a UKI signed in place on a disk image asks for a writable ESP instead of
# remounting a read-only one), the library's reader for SecureBoot, and a
# memory directory for a passphrase and a decrypted key. Behavior stays the
# same except where the library version is the fix, and each of those is
# pinned here.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    uki_setup
    ESP="$BATS_TEST_TMPDIR/esp"; mkdir -p "$ESP/EFI/Linux"
    uki_stub s 0x140000000
    cp "$BATS_TEST_TMPDIR/s.efi" "$ESP/EFI/Linux/linux.efi"
    : > "$BATS_TEST_TMPDIR/disk.img"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ESP='$ESP'; LAMBOOT_OFFLINE_ROOT=''; echo "\$*" >> '$BATS_TEST_TMPDIR/offline.log'; }
OVR
    uki_driver "$BATS_TEST_TMPDIR/overrides.sh"
    DISK="$BATS_TEST_TMPDIR/disk.img"
}

signing_fixture() {
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    printf 'lbt-swap-pass-3\n' > "$BATS_TEST_TMPDIR/pass"; chmod 0600 "$BATS_TEST_TMPDIR/pass"
    openssl genrsa -aes256 -passout "file:$BATS_TEST_TMPDIR/pass" -out "$BATS_TEST_TMPDIR/enc.key" 2048 2>/dev/null
    openssl req -x509 -new -key "$BATS_TEST_TMPDIR/enc.key" -passin "file:$BATS_TEST_TMPDIR/pass" -out "$BATS_TEST_TMPDIR/enc.crt" -subj /CN=lbt-enc -days 2
}

# --- offline_target_check ----------------------------------------------------

@test "--offline of a directory is exit 4: it is neither a block device nor an image file" {
    mkdir "$BATS_TEST_TMPDIR/not-a-disk"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/linux.efi --offline "$BATS_TEST_TMPDIR/not-a-disk"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"neither a block device nor an image file"* ]]
}

@test "--offline of an unreadable image is exit 4 and says so" {
    [ "$EUID" -ne 0 ] || skip "root reads any file"
    : > "$BATS_TEST_TMPDIR/locked.img"; chmod 000 "$BATS_TEST_TMPDIR/locked.img"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" measure /EFI/Linux/linux.efi --offline "$BATS_TEST_TMPDIR/locked.img"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"can't be read"* ]]
}

# --- the offline mode --------------------------------------------------------

@test "inspect, verify and measure --offline attach read-only, and in the inspect mode under --dry-run" {
    run "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/linux.efi --offline "$DISK"
    [ "$status" -eq 0 ]
    run "$BATS_TEST_TMPDIR/uki-driver" measure /EFI/Linux/linux.efi --offline "$DISK"
    [ "$status" -eq 0 ]
    [ "$(sort -u "$BATS_TEST_TMPDIR/offline.log")" = "$DISK ro" ]
    : > "$BATS_TEST_TMPDIR/offline.log"
    run "$BATS_TEST_TMPDIR/uki-driver" inspect /EFI/Linux/linux.efi --offline "$DISK" --dry-run
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "$DISK inspect" ]
}

@test "sign --offline in place asks for a writable ESP (rw-esp) and remounts nothing" {
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    printf '%s\n' '#!/bin/bash' 'echo "mount $*" >> "'"$BATS_TEST_TMPDIR"'/mount.log"' > "$BATS_TEST_TMPDIR/mount"
    chmod +x "$BATS_TEST_TMPDIR/mount"; PATH="$BATS_TEST_TMPDIR:$PATH"
    run "$BATS_TEST_TMPDIR/uki-driver" sign /EFI/Linux/linux.efi --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$DISK"
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "$DISK rw-esp" ]
    [ ! -e "$BATS_TEST_TMPDIR/mount.log" ]
    sbverify --cert "$BATS_TEST_TMPDIR/k.crt" "$ESP/EFI/Linux/linux.efi"
}

@test "sign --offline with --output writes to the host and attaches read-only; under --dry-run it only looks" {
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    run "$BATS_TEST_TMPDIR/uki-driver" sign /EFI/Linux/linux.efi --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$DISK" --output "$BATS_TEST_TMPDIR/out.efi"
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "$DISK ro" ]
    : > "$BATS_TEST_TMPDIR/offline.log"
    before=$(sha256sum < "$ESP/EFI/Linux/linux.efi")
    run "$BATS_TEST_TMPDIR/uki-driver" sign /EFI/Linux/linux.efi --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --offline "$DISK" --dry-run
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/offline.log")" = "$DISK inspect" ]
    [ "$before" = "$(sha256sum < "$ESP/EFI/Linux/linux.efi")" ]
}

# --- the Secure Boot variable ------------------------------------------------

@test "the tool no longer carries its own reader of SecureBoot: the library's lamboot_efivar_global_u8 decides" {
    [ -z "$(grep -n 'SecureBoot-8be4df61' "$UKI_TOOL")" ]
    grep -q 'lamboot_efivar_global_u8 SecureBoot' "$UKI_TOOL"
}

@test "a non-root run still follows LAMBOOT_EFIVARS_DIR: an unsigned image is refused while Secure Boot is enforcing" {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    uki_root
    uki_add_kernel 6.8.12-amd64
    uki_secure_boot 1
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 4 ]
    uki_secure_boot 0
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
}

# --- memory directory --------------------------------------------------------

@test "the decrypted key is kept in memory when the runtime directory is tmpfs (asked of the library)" {
    signing_fixture
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
_lamboot_fs_type() { echo "asked \$1" >> '$BATS_TEST_TMPDIR/fs.log'; printf tmpfs; }
OVR
    uki_driver "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" sign "$BATS_TEST_TMPDIR/s.efi" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --passphrase "file:$BATS_TEST_TMPDIR/pass" --output "$BATS_TEST_TMPDIR/signed.efi"
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/fs.log")" = "asked $XDG_RUNTIME_DIR/lamboot-tools" ]
    [[ "$stderr" != *"not in memory"* ]]
    sbverify --cert "$BATS_TEST_TMPDIR/enc.crt" "$BATS_TEST_TMPDIR/signed.efi"
}

@test "with no memory directory the run still works in the private session directory and says so" {
    signing_fixture
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
_lamboot_fs_type() { printf ext4; }
OVR
    uki_driver "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" sign "$BATS_TEST_TMPDIR/s.efi" --key "$BATS_TEST_TMPDIR/enc.key" --cert "$BATS_TEST_TMPDIR/enc.crt" --passphrase "file:$BATS_TEST_TMPDIR/pass" --output "$BATS_TEST_TMPDIR/signed.efi"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"not in memory"* ]]
    [ -z "$(find "$XDG_RUNTIME_DIR" "$TMPDIR" -name '*.key' 2>/dev/null)" ]
}
