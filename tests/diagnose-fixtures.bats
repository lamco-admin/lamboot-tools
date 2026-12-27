#!/usr/bin/env bats
# lamboot-diagnose against fixture trees built from real guest captures
# (VM 201 Fedora, VM 140 Fedora in setup mode, VM 120 Ubuntu). Nothing here
# reads the machine the tests run on.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

# scan_fixture NAME [ARGS...]: an online scan of the fixture, as a normal user.
scan_fixture() {
    local name="$1"; shift
    dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs "$name" "$BATS_TEST_TMPDIR/fx"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" "$@"
}

@test "a scan of the Ubuntu 120 fixture finds its kernels, loaders and BLS entries" {
    scan_fixture diagnose-ubuntu-120 --category esp --category kernel --category bootloader --category bls --category fstab
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .title | test("3 kernel")' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.count") | .status == "pass"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bls.count") | .title | test("3 BLS entries")' >/dev/null
}

@test "an empty MOK list is reported as zero certificates, in valid JSON (LAB-01, VM 201)" {
    scan_fixture diagnose-fedora-201 --category secure_boot
    [ "$status" -eq 0 ]
    printf '%s' "$output" | python3 -I -m json.tool >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.mok_enrolled") | .title == "0 cert(s) enrolled in MOK" and .context.count == 0' >/dev/null
}

@test "a MOK list with two certificates counts two" {
    export DC_MOK_RC=0
    export DC_MOK_LIST=$'[key 1]\nSHA1 Fingerprint: aa\n[key 2]\nSHA1 Fingerprint: bb'
    scan_fixture diagnose-fedora-201 --category secure_boot
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.mok_enrolled") | .context.count == 2' >/dev/null
}

@test "every fixture's --json output parses with python -I -m json.tool" {
    local name
    for name in diagnose-fedora-201 diagnose-fedora-140-setupmode diagnose-ubuntu-120; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        scan_fixture "$name"
        [ "$status" -eq 0 ] || [ "$status" -eq 2 ]
        printf '%s' "$output" | python3 -I -m json.tool >/dev/null
    done
}

@test "a BLS entry with no linux, efi or uki line is counted as broken" {
    dc_materialize diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    printf 'title only\nversion 1\n' > "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/neither.conf"
    printf 'title uki\nuki /EFI/Linux/a.efi\n' > "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/uki-entry.conf"
    dc_host_stubs diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.neither.valid") | .status == "fail"' >/dev/null
    echo "$output" | jq -e '[.findings[] | select(.id == "bls.uki-entry.valid")] | length == 0' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bls.count") | .title | test("2 invalid|1 invalid")' >/dev/null
    [ -z "$stderr" ]
}

@test "a hostile file name in /boot can't send an escape sequence to the terminal (T2-11)" {
    dc_materialize diagnose-ubuntu-120 "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs diagnose-ubuntu-120 "$BATS_TEST_TMPDIR/fx"
    : > "$BATS_TEST_TMPDIR/fx/root/boot/vmlinuz-9.9"$'\033]0;PWNED\007'"x"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --no-color --category kernel
    [[ "$output" == *"PWNED"* ]]
    [[ "$output" != *$'\033'* ]]
    [[ "$output" != *$'\007'* ]]
}

@test "setup mode is its own finding, a warning, and 'Secure Boot is disabled' is no longer a pass (T2-26, VM 140)" {
    scan_fixture diagnose-fedora-140-setupmode --category secure_boot
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.setup_mode") | .severity == "warning" and .status == "warn" and .context.setup_mode == true and (.message | test("Platform Key"))' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.enabled") | .severity == "warning" and .status == "warn" and .title == "Secure Boot is disabled" and .context.enabled == false' >/dev/null
    echo "$output" | jq -e '.summary.status == "warn"' >/dev/null
}

@test "Secure Boot disabled in user mode is a warning, with setup mode reported as a pass" {
    dc_prepare diagnose-fedora-140-setupmode
    printf 'SecureBoot 0\nSetupMode 0\n' > "$BATS_TEST_TMPDIR/ev.txt"
    rm -f "$BATS_TEST_TMPDIR/fx/efivars/"*
    dc_guid_write() { printf '\x07\x00\x00\x00\x0'"$2" > "$BATS_TEST_TMPDIR/fx/efivars/$1-$(dc_guid "$1")"; }
    dc_guid_write SecureBoot 0; dc_guid_write SetupMode 0
    dc_run --category secure_boot
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.enabled") | .severity == "warning"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.setup_mode") | .severity == "info" and .status == "pass" and .context.setup_mode == false' >/dev/null
}

@test "Secure Boot enabled in user mode passes both findings (VM 201)" {
    scan_fixture diagnose-fedora-201 --category secure_boot
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.enabled") | .severity == "info" and .status == "pass"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.setup_mode") | .status == "pass"' >/dev/null
}

@test "an unreadable SetupMode variable is a skip, not user mode" {
    dc_prepare diagnose-fedora-201
    rm -f "$BATS_TEST_TMPDIR/fx/efivars/SetupMode-"*
    dc_run --category secure_boot
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.setup_mode") | .status == "skip"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "secure_boot.enabled") | .status == "pass"' >/dev/null
}

# set_secure_boot VALUE: change the fixture's SecureBoot variable.
set_secure_boot() {
    printf '\x07\x00\x00\x00\x0'"$1" > "$BATS_TEST_TMPDIR/fx/efivars/SecureBoot-$(dc_guid SecureBoot)"
}

# sign_stub FILE: give the PE stub a certificate table entry, which is all the
# file check looks at.
sign_stub() {
    python3 -I -c '
import struct, sys
p = sys.argv[1]
d = bytearray(open(p, "rb").read())
pe = struct.unpack_from("<I", d, 0x3c)[0]
opt = pe + 24
struct.pack_into("<I", d, opt + 108, 16)
struct.pack_into("<II", d, opt + 112 + 32, 0x400, 16)
open(p, "wb").write(d)' "$1"
}

@test "a BOOTX64.EFI that is LamBoot without shim can't boot under Secure Boot, and the unsigned one is an error (LABC-03)" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .severity == "error" and .status == "fail" and .title == "Fallback loader can'"'"'t boot under Secure Boot" and .context.loader == "lamboot" and .context.signature == "unsigned" and (.message | test("shim"))' >/dev/null
    [ "$status" -eq 2 ]
}

@test "a signed bare loader at the fallback path is a warning: the file can't say whether db trusts it" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    sign_stub "$BATS_TEST_TMPDIR/fx/esp/EFI/BOOT/BOOTX64.EFI"
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .severity == "warning" and .context.signature == "signed" and (.message | test("db"))' >/dev/null
}

@test "without python3 the signature is 'could not verify', said as a warning" {
    dc_prepare diagnose-opensuse-130-btrfs
    set_secure_boot 1
    dc_stub python3 "exit 1"
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .severity == "warning" and .context.signature == "unknown" and (.message | test("could not be verified"))' >/dev/null
}

@test "shim at the fallback path passes with Secure Boot on, by its bytes (VM 370, VM 201)" {
    local name
    for name in diagnose-debian-370-shim-grub diagnose-fedora-201; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_prepare "$name"
        dc_run --category esp
        echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "pass" and .title == "Fallback loader is shim" and .context.identified == "hash"' >/dev/null
    done
}

@test "the old warning 'Fallback loader is not LamBoot' is gone from a shim guest (VM 370 and VM 120 said it)" {
    dc_prepare diagnose-debian-370-shim-grub
    dc_run --category esp
    [ "$(dc_fjq 'select(.id == "esp.fallback_path") | .title')" != "Fallback loader is not LamBoot" ]
}

@test "the bare LamBoot 0.11.14 at the fallback path of VM 120 is LamBoot, not shim for the helpers beside it (LABR-05)" {
    dc_prepare diagnose-ubuntu-120
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "warn" and .context.loader == "lamboot" and .context.identified == "strings" and .context.signature == "signed" and (.message | test("shim isn.t in front")) and (.message | test("next to it") | not)' >/dev/null
}

@test "with Secure Boot off a bare LamBoot fallback passes and says what Secure Boot would need (VM 130)" {
    dc_prepare diagnose-opensuse-130-btrfs
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "pass" and .title == "Fallback loader is LamBoot" and (.message | test("shim would have to be in front"))' >/dev/null
}

@test "a fallback that is a copy of systemd-boot is named by its bytes (VM 391, VM 392)" {
    local name
    for name in diagnose-fedora-391-sdboot diagnose-arch-392-uki; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_prepare "$name"
        dc_run --category esp
        echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "pass" and .context.loader == "systemd-boot"' >/dev/null
    done
}

@test "an unreadable Secure Boot state is 'could not verify', not a pass on the strength of nothing" {
    dc_prepare diagnose-opensuse-130-btrfs
    rm -f "$BATS_TEST_TMPDIR/fx/efivars/SecureBoot-"*
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .context.secure_boot == "unknown" and (.message | test("could not be verified"))' >/dev/null
}
