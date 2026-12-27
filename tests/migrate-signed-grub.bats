#!/usr/bin/env bats
# Debian's signed GRUB is its own package. Without it grub-install puts no shim
# on the ESP, and the converted system can't have Secure Boot on.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    printf 'ID=debian\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    ESPD="$LAMBOOT_ETC_ROOT/boot/efi/EFI"
    export SIGNED_PE="$BATS_TEST_TMPDIR/signed" HAVE_SIGNED="$BATS_TEST_TMPDIR/have-signed"
    mkdir -p "$SIGNED_PE"
    for n in shim grub mm; do signed_pe "$SIGNED_PE/$n" "$n"; done
    migrate_fake_pe "$SIGNED_PE/unsigned" unsigned
    printf "menuentry x {\n\tlinux /boot/vmlinuz-6.12 root=UUID=1111-2222\n}\n" > "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
    tool dpkg 'exit 1'
    tool apt-cache 'exit 0'
    tool apt-get '[[ " $* " != *" grub-efi-amd64-signed"* ]] || [[ " $* " == *" -s "* ]] || : > "$HAVE_SIGNED"'
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

tool() {
    printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$STUB_LOG"\n%s\n' "$1" "$2" > "$BATS_TEST_TMPDIR/stubs/$1"
    chmod +x "$BATS_TEST_TMPDIR/stubs/$1"
}
signed_pe() {
    migrate_fake_pe "$1" "$2"
    truncate -s 400 "$1"
    printf '\x08\x00\x00\x00' | /usr/bin/dd of="$1" bs=1 seek=300 conv=notrunc status=none
}
# As Debian's grub-install does: shim only goes with the signed GRUB.
debian_grub_install() {
    ( lg_stubs ); cp "$BATS_TEST_TMPDIR/stubs/grub-install" "$BATS_TEST_TMPDIR/bios-grub-install"
    cat > "$BATS_TEST_TMPDIR/stubs/grub-install" <<GI
#!/bin/bash
printf '%s\n' "grub-install \$*" >> "\$STUB_LOG"
if [[ " \$* " == *" --target=i386-pc "* ]]; then exec "$BATS_TEST_TMPDIR/bios-grub-install" "\$@"; fi
for a in "\$@"; do case "\$a" in --efi-directory=*) esp="\${a#*=}" ;; --bootloader-id=*) id="\${a#*=}" ;; esac; done
d="\$LAMBOOT_ETC_ROOT\$esp/EFI/\$id"; mkdir -p "\$d"
if [[ -e "\$HAVE_SIGNED" ]]; then
    cp "\$SIGNED_PE/shim" "\$d/shimx64.efi"; cp "\$SIGNED_PE/grub" "\$d/grubx64.efi"; cp "\$SIGNED_PE/mm" "\$d/mmx64.efi"
else
    cp "\$SIGNED_PE/unsigned" "\$d/grubx64.efi"
fi
GI
}
run_grub() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --esp-size 64 --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK"; }
say() { run bash -c 'source "$1"; OPT_BOOTLOADER=grub-efi; "${@:2}"' _ "$MIG_TOOL" "$@" </dev/null; }

@test "a Debian conversion installs the signed GRUB and the fallback path starts shim" {
    debian_grub_install
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^apt-get install -y grub-efi-amd64 shim-signed grub-efi-amd64-signed$' "$STUB_LOG" || { cat "$STUB_LOG" >&2; return 1; }
    cmp "$ESPD/BOOT/BOOTX64.EFI" "$SIGNED_PE/shim"
    cmp "$ESPD/BOOT/grubx64.efi" "$SIGNED_PE/grub"
    [[ "$output" != *"Secure Boot must stay off"* ]]
    grep -q '^apt-get install -y --download-only .*grub-efi-amd64-signed' "$STUB_LOG"
}

@test "where apt offers no signed GRUB the run goes on and says Secure Boot must stay off" {
    tool apt-cache '[[ "$*" != *grub-efi-amd64-signed* ]]'
    debian_grub_install
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -q '^apt-get .*grub-efi-amd64-signed' "$STUB_LOG"
    grep -q '^apt-get install -y grub-efi-amd64 shim-signed$' "$STUB_LOG"
    [[ "$output" == *"Secure Boot must stay off"* ]]
}

@test "a signed GRUB that apt can't install doesn't stop the run" {
    tool apt-get '[[ " $* " == *" -s "* || " $* " != *" grub-efi-amd64-signed"* ]] || exit 100'
    debian_grub_install
    run_grub
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"couldn't install grub-efi-amd64-signed"*"Secure Boot must stay off"* ]] || { echo "$output" >&2; return 1; }
}

@test "preflight and a dry run name the packages" {
    mc_run preflight --disk "$ROOTDISK" --esp-size 64
    [[ "$output" == *"GRUB for UEFI packages: grub-efi-amd64 shim-signed grub-efi-amd64-signed"* ]] || { echo "$output" >&2; return 1; }
    mc_run to-uefi --method A --disk "$ROOTDISK" --esp-size 64 --dry-run
    [[ "$output" == *"GRUB for UEFI packages: grub-efi-amd64 shim-signed grub-efi-amd64-signed"* ]] || { echo "$output" >&2; return 1; }
}

@test "Ubuntu gets the same three; a system whose GRUB has its own directory doesn't" {
    printf 'ID=ubuntu\nID_LIKE=debian\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    say loader_plan_text
    [[ "$output" == *"shim-signed grub-efi-amd64-signed" ]] || { echo "$output" >&2; return 1; }
    printf 'ID=kali\nID_LIKE=debian\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    say loader_plan_text
    [[ "$output" == *"grub-efi-amd64 shim-signed" ]] || { echo "$output" >&2; return 1; }
}
