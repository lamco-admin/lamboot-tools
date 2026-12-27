#!/usr/bin/env bats
# audit.last_boot_verdict reports what lamboot-inspect says about the last
# boot, when LamBoot is the loader that started it (its exit codes and summary
# line are the contract of document 23).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

# inspect_stub VERDICT RC: a lamboot-inspect that prints the envelope with that verdict.
inspect_stub() {
    local line="lamboot-inspect: verdict=$1 events=25 verified_via=shim_mok kernel_sha256=63bd303c089e boot=7c8753a7c798"
    printf '{"schema_version":"v1","tool":"lamboot-inspect","exit_code":%s,"findings":[],"data":{"verdict":"%s","summary_line":"%s"}}\n' "$2" "$1" "$line" > "$BATS_TEST_TMPDIR/inspect.json"
    dc_stub lamboot-inspect "echo \"\$*\" >> '$BATS_TEST_TMPDIR/inspect.args'; cat '$BATS_TEST_TMPDIR/inspect.json'; exit $2"
    export LAMBOOT_DIAGNOSE_INSPECT="$DC_BIN/lamboot-inspect"
}

lamboot_booted() {
    dc_prepare diagnose-fedora-201
    dc_set_loader_info "$BATS_TEST_TMPDIR/fx/efivars" "LamBoot 0.17.1"
}

@test "an ok verdict is a pass that carries the summary line" {
    lamboot_booted; inspect_stub ok 0
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '"\(.severity) \(.status)"')" = "info pass" ]
    [[ "$(f audit.last_boot_verdict '.message')" == *"verdict=ok events=25"* ]]
    [ "$(f audit.last_boot_verdict '.context.verdict')" = "ok" ]
    grep -q -- 'diagnose --json --severity warn' "$BATS_TEST_TMPDIR/inspect.args"
}

@test "a warn verdict is a warning and a fail verdict is an error" {
    lamboot_booted; inspect_stub warn 0
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '"\(.severity) \(.status)"')" = "warning warn" ]
    inspect_stub fail 2
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '"\(.severity) \(.status)"')" = "error fail" ]
    [ "$status" -eq 2 ]
}

@test "exit 3 (no trust log) and exit 7 (requires root) are skips" {
    lamboot_booted; dc_stub lamboot-inspect "exit 3"; export LAMBOOT_DIAGNOSE_INSPECT="$DC_BIN/lamboot-inspect"
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [[ "$(f audit.last_boot_verdict '.message')" == *"trust log"* ]]
    dc_stub lamboot-inspect "exit 7"
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [ "$(f audit.last_boot_verdict '.context.reason')" = "requires root" ]
}

@test "a missing lamboot-inspect is a skip, with no fallback to whatever is on the path" {
    lamboot_booted; inspect_stub ok 0
    export LAMBOOT_DIAGNOSE_INSPECT="$BATS_TEST_TMPDIR/not-there"
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [[ "$(f audit.last_boot_verdict '.message')" == *"isn't installed"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/inspect.args" ]
}

@test "when GRUB started this boot the stale LamBoot verdict is not reported, and inspect isn't run" {
    dc_prepare diagnose-fedora-201
    dc_set_loader_info "$BATS_TEST_TMPDIR/fx/efivars" "GRUB 2.12"
    inspect_stub ok 0
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [[ "$(f audit.last_boot_verdict '.message')" == *"GRUB 2.12"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/inspect.args" ]
    dc_set_loader_info "$BATS_TEST_TMPDIR/fx/efivars"
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [ ! -e "$BATS_TEST_TMPDIR/inspect.args" ]
}

@test "a LoaderInfo left by an earlier LamBoot boot doesn't report that boot's verdict" {
    dc_prepare diagnose-fedora-201
    dc_set_loader_info "$BATS_TEST_TMPDIR/fx/efivars" "LamBoot 0.17.1"
    rm "$BATS_TEST_TMPDIR"/fx/efivars/LoaderImageIdentifier-*
    inspect_stub ok 0
    dc_run --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [ ! -e "$BATS_TEST_TMPDIR/inspect.args" ]
}

@test "there is no verdict finding when LamBoot isn't installed" {
    dc_prepare diagnose-fedora-391-sdboot
    inspect_stub ok 0
    dc_run --category lamboot
    [ -z "$(f audit.last_boot_verdict '.id')" ]
}

@test "an offline scan skips it, since LoaderInfo belongs to the running system" {
    lamboot_booted; inspect_stub ok 0
    : > "$BATS_TEST_TMPDIR/disk.img"
    cat > "$BATS_TEST_TMPDIR/off.sh" <<OVR
offline_setup() { LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_LOOP_DEV=/dev/loop9; LAMBOOT_OFFLINE_ESP='$BATS_TEST_TMPDIR/fx/esp'; LAMBOOT_OFFLINE_ROOT='$BATS_TEST_TMPDIR/fx/root'; }
OVR
    dc_driver lamboot-diagnose "$BATS_TEST_TMPDIR/off.sh"
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img" --category lamboot
    [ "$(f audit.last_boot_verdict '.status')" = "skip" ]
    [ ! -e "$BATS_TEST_TMPDIR/inspect.args" ]
}
