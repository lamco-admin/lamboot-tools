#!/usr/bin/env bats
# What diagnose says about the boot configuration files it can read without
# root: the NVRAM entries' targets on the ESP, systemd-boot's loader.conf,
# LamBoot's policy.toml and the reasons in LamBoot's trust log. Each check has a
# fixture that fires it and one that doesn't.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

# ── NVRAM entry targets ─────────────────────────────────────────────────────

# efi_list BODY: what efibootmgr -v prints.
efi_list() {
    printf '%b' "$1" > "$BATS_TEST_TMPDIR/efibootmgr.out"
    dc_stub efibootmgr "cat '$BATS_TEST_TMPDIR/efibootmgr.out'"
}

PU=cd2d2f09-af09-45d8-af70-db6cf341a8dc

@test "every entry that names a file on this ESP finds it: a pass" {
    dc_prepare diagnose-fedora-201
    efi_list "BootCurrent: 0001\nBootOrder: 0001,0004\nBoot0001* Fedora\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\fedora\\\\shimx64.efi\nBoot0004* QEMU\tPciRoot(0x0)/Pci(0x1,0x0)\n"
    dc_run --category boot_entries
    [ "$(f boot_entries.target_exists '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f boot_entries.target_exists '.context.checked')" = "1" ]
}

@test "an entry whose file is gone is a warning naming it, and an error when it is the first in BootOrder" {
    dc_prepare diagnose-fedora-201
    efi_list "BootCurrent: 0001\nBootOrder: 0001,0002\nBoot0001* Fedora\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\fedora\\\\shimx64.efi\nBoot0002* Gone\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\gone\\\\grubx64.efi\n"
    dc_run --category boot_entries
    [ "$(f boot_entries.target_exists '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f boot_entries.target_exists '.message')" == *"Boot0002"*"EFI"*"gone"* ]]
    [ "$(f boot_entries.target_exists '.context.missing | length')" = "1" ]
    efi_list "BootOrder: 0002,0001\nBoot0001* Fedora\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\fedora\\\\shimx64.efi\nBoot0002* Gone\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\gone\\\\grubx64.efi\n"
    dc_run --category boot_entries
    [ "$(f boot_entries.target_exists '"\(.severity) \(.status)"')" = "error fail" ]
    [ "$status" -eq 2 ]
}

@test "an entry on another disk's partition isn't judged against this ESP" {
    dc_prepare diagnose-fedora-201
    efi_list "BootOrder: 0003\nBoot0003* Other\tHD(1,GPT,11111111-2222-3333-4444-555555555555,0x800,0x1000)/\\\\EFI\\\\x\\\\y.efi\n"
    dc_run --category boot_entries
    [ "$(f boot_entries.target_exists '.status')" = "pass" ]
    [ "$(f boot_entries.target_exists '.context.other_partition')" = "1" ]
}

@test "the entry check says requires root for an ESP this user can't list, and skips when the ESP's partition isn't known" {
    dc_prepare diagnose-fedora-201
    efi_list "BootOrder: 0001\nBoot0001* Fedora\tHD(1,GPT,$PU,0x800,0x12c000)/\\\\EFI\\\\fedora\\\\shimx64.efi\n"
    chmod 000 "$BATS_TEST_TMPDIR/fx/esp"
    dc_run --category boot_entries
    chmod 755 "$BATS_TEST_TMPDIR/fx/esp"
    [ "$(f boot_entries.target_exists '.status')" = "skip" ]
    [ "$(f boot_entries.target_exists '.context.reason')" = "requires root" ]
    dc_stub lsblk "exit 0"
    dc_run --category boot_entries
    [ "$(f boot_entries.target_exists '.status')" = "skip" ]
    [[ "$(f boot_entries.target_exists '.message')" == *"partition"* ]]
}

# ── loader.conf ─────────────────────────────────────────────────────────────

lc() {
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/loader"
    printf '%b' "$1" > "$BATS_TEST_TMPDIR/fx/esp/loader/loader.conf"
}

@test "a valid loader.conf passes, and a default that matches an entry is named" {
    dc_prepare diagnose-fedora-201
    lc "# comment\ntimeout 5\ndefault 37a4ae125ec04679814eeb5ae8b367ed-6.19.12*\nconsole-mode max\neditor no\n"
    dc_run --category bootloader
    [ "$(f bootloader.loader_conf '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f bootloader.loader_conf '.context.keys')" = "4" ]
}

@test "loader.conf with an unknown key, a bad value or a default that matches no entry is a warning" {
    dc_prepare diagnose-fedora-201
    lc "timeout soon\nfrobnicate yes\ndefault nothing-like-this*\neditor maybe\n"
    dc_run --category bootloader
    [ "$(f bootloader.loader_conf '"\(.severity) \(.status)"')" = "warning warn" ]
    local msg; msg="$(f bootloader.loader_conf '.message')"
    [[ "$msg" == *"timeout"* && "$msg" == *"frobnicate"* && "$msg" == *"nothing-like-this"* && "$msg" == *"editor"* ]]
}

@test "there is no loader.conf finding when the file isn't there" {
    dc_prepare diagnose-fedora-201
    dc_run --category bootloader
    [ -z "$(f bootloader.loader_conf '.id')" ]
}

# ── LamBoot's policy.toml ───────────────────────────────────────────────────

pol() {
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot"
    printf '%b' "$1" > "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/policy.toml"
}

@test "a policy.toml in the form LamBoot ships passes" {
    dc_prepare diagnose-fedora-201
    pol 'version = 1\ndefault_timeout_ms = 5000\n[security]\ncrash_threshold = 3\n[watchdog]\nenabled = true\ngrace_seconds = 300\n[loader]\nnative_pe = "auto"\n'
    dc_run --category lamboot
    [ "$(f lamboot.policy '"\(.severity) \(.status)"')" = "info pass" ]
}

@test "a policy.toml that doesn't parse is an error with the line number" {
    dc_prepare diagnose-fedora-201
    pol 'version = 1\n[security\ncrash_threshold = 3\n'
    dc_run --category lamboot
    [ "$(f lamboot.policy '"\(.severity) \(.status)"')" = "error fail" ]
    [[ "$(f lamboot.policy '.message')" == *"line 2"* ]]
    [ "$status" -eq 2 ]
}

@test "a wrong type, an out-of-range value and a key in the wrong table are warnings" {
    dc_prepare diagnose-fedora-201
    pol 'version = 1\n[security]\ncrash_threshold = "three"\n[watchdog]\ngrace_seconds = 9000\n[bls]\nbls_ignore_sort_key = true\n[loader]\nnative_pe = "sometimes"\n'
    dc_run --category lamboot
    [ "$(f lamboot.policy '"\(.severity) \(.status)"')" = "warning warn" ]
    local msg; msg="$(f lamboot.policy '.message')"
    [[ "$msg" == *"crash_threshold"* && "$msg" == *"grace_seconds"* && "$msg" == *"bls_ignore_sort_key"* && "$msg" == *"native_pe"* ]]
    [[ "$msg" == *"root of policy.toml"* ]]
}

@test "a key this tool doesn't know is information, not a warning" {
    dc_prepare diagnose-fedora-201
    pol 'version = 1\nsome_future_key = 1\n'
    dc_run --category lamboot
    [ "$(f lamboot.policy '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f lamboot.policy '.context.unknown_keys | length')" = "1" ]
}

@test "there is no policy finding when LamBoot has no policy.toml" {
    dc_prepare diagnose-fedora-201
    rm -f "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/policy.toml"
    dc_run --category lamboot
    [ -z "$(f lamboot.policy '.id')" ]
}

# ── trust-log reasons ───────────────────────────────────────────────────────

@test "a root logical volume LamBoot can't open (not_linear) is a warning in plain words" {
    dc_prepare diagnose-fedora-201
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/loader"
    cp "$DC_FIXTURES/diagnose-common/trust-lvm-thin.log" "$BATS_TEST_TMPDIR/fx/esp/loader/boot-trust.log"
    dc_run --category lamboot
    [ "$(f lamboot.fs_reason '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f lamboot.fs_reason '.message')" == *"root"*"not linear"* ]]
    [ "$(f lamboot.fs_reason '.context.reasons[0].reason')" = "not_linear" ]
}

@test "the candidate-name searches in a normal boot (no_such_lv, other_pv) aren't a problem" {
    dc_prepare diagnose-fedora-201
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/reports"
    cp "$DC_FIXTURES/diagnose-common/trust-lvm-ubuntu.log" "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot/reports/trust.log"
    dc_run --category lamboot
    [ "$(f lamboot.fs_reason '"\(.severity) \(.status)"')" = "info pass" ]
}

@test "there is no reason finding without a trust log" {
    dc_prepare diagnose-fedora-201
    dc_run --category lamboot
    [ -z "$(f lamboot.fs_reason '.id')" ]
}

@test "a trust log line that doesn't parse is ignored, not fatal" {
    dc_prepare diagnose-fedora-201
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/loader"
    { cat "$DC_FIXTURES/diagnose-common/trust-lvm-thin.log"; printf 'garbage {{{\n'; } > "$BATS_TEST_TMPDIR/fx/esp/loader/boot-trust.log"
    dc_run --category lamboot
    [ "$(f lamboot.fs_reason '.status')" = "warn" ]
    printf '%s' "$output" | python3 -I -m json.tool >/dev/null
}
