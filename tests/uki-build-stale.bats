#!/usr/bin/env bats
# "Unchanged" is decided from the inputs. When the initramfs of an installed
# kernel is regenerated (same version, new bytes), install builds, signs and
# replaces the image on the ESP, signed or not, and through the hook; an
# unchanged install still exits 3 and signs nothing; --keep prunes on every run,
# including the one that exits 3.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    command -v sbsign >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1 || skip "sbsigntool or openssl not installed"
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    uki_setup; uki_root; uki_keys
    SIGN=(--key "$BATS_TEST_TMPDIR/db.key" --cert "$BATS_TEST_TMPDIR/db.crt")
    IMG() { printf '%s/EFI/Linux/%s-%s.efi' "$ESP" "$UKI_MID" "$1"; }
    uki_running 6.8.99-other
}

initrd_of() {   # initrd_of FILE: sha256 of the .initrd section
    objcopy -O binary --only-section=.initrd "$1" "$BATS_TEST_TMPDIR/initrd.out" && sha256sum < "$BATS_TEST_TMPDIR/initrd.out"
}

@test "signed: a regenerated initramfs reaches the ESP, and an unchanged run still exits 3 without signing" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    before=$(sha256sum < "$(IMG 6.8.12-amd64)")
    printf 'x' >> "$ROOT/boot/initrd.img-6.8.12-amd64"
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    [ "$before" != "$(sha256sum < "$(IMG 6.8.12-amd64)")" ]
    [ "$(initrd_of "$(IMG 6.8.12-amd64)")" = "$(sha256sum < "$ROOT/boot/initrd.img-6.8.12-amd64")" ]
    sbverify --cert "$BATS_TEST_TMPDIR/db.crt" "$(IMG 6.8.12-amd64)"
    uki_stub_on_path sbsign 'echo called >> "'"$BATS_TEST_TMPDIR"'/sbsign.calls"; exit 1'
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 3 ]
    [ ! -e "$BATS_TEST_TMPDIR/sbsign.calls" ]
}

@test "unsigned: a regenerated initramfs reaches the ESP too" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    before=$(sha256sum < "$(IMG 6.8.12-amd64)")
    printf 'x' >> "$ROOT/boot/initrd.img-6.8.12-amd64"
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}"
    [ "$status" -eq 0 ]
    [ "$before" != "$(sha256sum < "$(IMG 6.8.12-amd64)")" ]
    [ "$(initrd_of "$(IMG 6.8.12-amd64)")" = "$(sha256sum < "$ROOT/boot/initrd.img-6.8.12-amd64")" ]
}

@test "a changed command line, os-release or kernel reaches the ESP as well" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    for change in cmdline osrel kernel; do
        before=$(sha256sum < "$(IMG 6.8.12-amd64)")
        case "$change" in
            cmdline) printf 'root=UUID=bbbb ro quiet\n' > "$ROOT/etc/kernel/cmdline" ;;
            osrel)   printf 'ID=lbt\nNAME="LamBoot test two"\n' > "$ROOT/etc/os-release" ;;
            kernel)  printf 'more' >> "$ROOT/boot/vmlinuz-6.8.12-amd64" ;;
        esac
        run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
        [ "$status" -eq 0 ] || { echo "$change: status $status"; return 1; }
        [ "$before" != "$(sha256sum < "$(IMG 6.8.12-amd64)")" ] || { echo "$change didn't reach the ESP"; return 1; }
    done
}

@test "a different signing key or certificate re-signs the same image" {
    uki_add_kernel 6.8.12-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" "${SIGN[@]}"
    [ "$status" -eq 0 ]
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k2.key" -out "$BATS_TEST_TMPDIR/k2.crt" -subj /CN=lbt-second -days 2 2>/dev/null
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --key "$BATS_TEST_TMPDIR/k2.key" --cert "$BATS_TEST_TMPDIR/k2.crt"
    [ "$status" -eq 0 ]
    sbverify --cert "$BATS_TEST_TMPDIR/k2.crt" "$(IMG 6.8.12-amd64)"
}

@test "through the Debian hook: a regenerated initramfs is logged as exit 0 and reaches the ESP" {
    uki_add_kernel 6.8.12-amd64
    printf 'key = %s\ncert = %s\n' "$BATS_TEST_TMPDIR/db.key" "$BATS_TEST_TMPDIR/db.crt" > "$BATS_TEST_TMPDIR/hook.conf"; chmod 0600 "$BATS_TEST_TMPDIR/hook.conf"
    uki_stub_on_path lamboot-uki-build "exec '$DRV' \"\$@\" --root '$ROOT' --esp '$ESP' --stage-dir '$STAGE' --backend objcopy --config '$BATS_TEST_TMPDIR/hook.conf'"
    export LAMBOOT_UKI_HOOK_LOG="$BATS_TEST_TMPDIR/hook.log"
    HOOK="$BATS_TEST_DIRNAME/../contrib/kernel-hooks/debian/postinst.d/zz-lamboot-uki"
    run "$HOOK" 6.8.12-amd64 /boot/vmlinuz
    grep -q 'install exit 0' "$LAMBOOT_UKI_HOOK_LOG"
    before=$(sha256sum < "$(IMG 6.8.12-amd64)")
    printf 'x' >> "$ROOT/boot/initrd.img-6.8.12-amd64"
    run "$HOOK" 6.8.12-amd64 /boot/vmlinuz
    [ "$(tail -1 "$LAMBOOT_UKI_HOOK_LOG" | grep -oE 'install exit [0-9]+')" = "install exit 0" ]
    [ "$before" != "$(sha256sum < "$(IMG 6.8.12-amd64)")" ]
    run "$HOOK" 6.8.12-amd64 /boot/vmlinuz
    [ "$(tail -1 "$LAMBOOT_UKI_HOOK_LOG" | grep -oE 'install exit [0-9]+')" = "install exit 3" ]
}

# --- LABS-08 ------------------------------------------------------------------

@test "--keep prunes on an install that changes nothing, reports it, and still exits 3" {
    for v in 6.8.10-amd64 6.8.11-amd64 6.8.12-amd64; do uki_add_kernel "$v"; run "$DRV" install --kernel "$v" "${UKI_ARGS[@]}" --keep 5; [ "$status" -eq 0 ]; done
    before=$(sha256sum < "$(IMG 6.8.12-amd64)")
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --keep 1 --json
    [ "$status" -eq 3 ]
    [ ! -e "$(IMG 6.8.10-amd64)" ]
    [ ! -e "$(IMG 6.8.11-amd64)" ]
    [ "$before" = "$(sha256sum < "$(IMG 6.8.12-amd64)")" ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.install.unchanged") | .context.pruned == 2' >/dev/null
    [ -n "$(find "$LAMBOOT_BACKUP_ROOT" -name "$UKI_MID-6.8.10-amd64.efi" -path '*files*')" ]
}

@test "--keep never removes the running kernel's image on an unchanged run either" {
    for v in 6.8.10-amd64 6.8.12-amd64; do uki_add_kernel "$v"; run "$DRV" install --kernel "$v" "${UKI_ARGS[@]}" --keep 5; [ "$status" -eq 0 ]; done
    uki_running 6.8.10-amd64
    run "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --keep 1
    [ "$status" -eq 3 ]
    [ -e "$(IMG 6.8.10-amd64)" ]
}

@test "--dry-run on an unchanged install still prints what would be pruned and changes nothing" {
    for v in 6.8.10-amd64 6.8.12-amd64; do uki_add_kernel "$v"; run "$DRV" install --kernel "$v" "${UKI_ARGS[@]}" --keep 5; [ "$status" -eq 0 ]; done
    run --separate-stderr "$DRV" install --kernel 6.8.12-amd64 "${UKI_ARGS[@]}" --keep 1 --dry-run
    [ "$status" -eq 0 ]
    [ -e "$(IMG 6.8.10-amd64)" ]
    [[ "$stderr" == *"would remove"* ]]
}
