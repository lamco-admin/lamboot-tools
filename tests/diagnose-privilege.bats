#!/usr/bin/env bats
# lamboot-diagnose as a normal user says "requires root" where it can't read,
# and its exit code reflects only what it could determine (T2-03, LAB-03).
# The ESP and the BLS directory of the VM 201 and VM 140 captures are mode 0700
# and root-owned; here they are made unreadable to the test user.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    [ "$(id -u)" -ne 0 ] || skip "root can read a mode 000 directory"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
}

teardown() {
    chmod -R u+rwx "$BATS_TEST_TMPDIR/fx" 2>/dev/null || true
}

# user_scan FIXTURE [ARGS...]: an online scan with the ESP and BLS directory unreadable.
user_scan() {
    local name="$1"; shift
    dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs "$name" "$BATS_TEST_TMPDIR/fx"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    # The root device can't be opened by a user, and blkid says nothing about it.
    : > "$BATS_TEST_TMPDIR/fake-disk"
    chmod 000 "$BATS_TEST_TMPDIR/fake-disk"
    printf 'resolve_root_disk() { printf "%%s" "%s"; }\n' "$BATS_TEST_TMPDIR/fake-disk" >> "$DC_OVERRIDES"
    dc_stub blkid "[ -r \"\${@: -1}\" ] && echo gpt; exit 0"
    dc_stub lsblk "case \"\$*\" in *PARTTYPE*) echo c12a7328-f81f-11d2-ba4b-00a0c93ec93b ;; *PTTYPE*) printf '%s' \"\${DC_UDEV_PTTYPE:-}\" ;; esac"
    chmod 000 "$BATS_TEST_TMPDIR/fx/esp" "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries" 2>/dev/null || true
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" "$@"
}

@test "an unreadable ESP gives requires-root skips and no critical finding (T2-03, VM 140)" {
    user_scan diagnose-fedora-140-setupmode
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '[.findings[] | select(.severity == "critical" or .severity == "error")] | length == 0' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.count") | .status == "skip" and (.message | startswith("requires root"))' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "esp.fallback_path") | .status == "skip" and (.message | startswith("requires root"))' >/dev/null
}

@test "a requires-root skip carries its reason in the context" {
    user_scan diagnose-fedora-140-setupmode
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.count") | .context.reason == "requires root"' >/dev/null
}

@test "an unreadable BLS directory is a skip, not 'no BLS entries found' (VM 201)" {
    user_scan diagnose-fedora-201
    echo "$output" | jq -e '.findings[] | select(.id == "bls.count") | .status == "skip" and (.message | startswith("requires root"))' >/dev/null
}

@test "an unreadable disk is a skip when the udev database has no answer (LAB-03)" {
    user_scan diagnose-ubuntu-120
    echo "$output" | jq -e '.findings[] | select(.id == "partition_table.type") | .status == "skip" and (.message | startswith("requires root"))' >/dev/null
    [ "$status" -eq 0 ]
}

@test "an unreadable disk still gets its partition table from the udev database" {
    DC_UDEV_PTTYPE=gpt user_scan diagnose-ubuntu-120
    echo "$output" | jq -e '.findings[] | select(.id == "partition_table.type") | .status == "pass" and (.title | test("GPT"))' >/dev/null
}

@test "an unprivileged run's exit code reflects what it could determine" {
    user_scan diagnose-fedora-201
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.summary.findings_by_severity.critical == 0 and .summary.findings_by_severity.error == 0' >/dev/null
}

@test "the same scan with everything readable still reports a missing bootloader as critical" {
    dc_materialize diagnose-fedora-140-setupmode "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs diagnose-fedora-140-setupmode "$BATS_TEST_TMPDIR/fx"
    # Critical needs positive evidence that nothing boots: no EFI binary at all
    # (a shim or the fallback loader left behind would not be that).
    find "$BATS_TEST_TMPDIR/fx/esp/EFI" -iname '*.efi' -delete
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    run --separate-stderr lamboot-diagnose-driver --json --esp "$BATS_TEST_TMPDIR/fx/esp" --category esp --category bootloader
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.count") | .severity == "critical"' >/dev/null
}
