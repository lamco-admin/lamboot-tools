#!/usr/bin/env bats
# lamboot-doctor never hands text to a shell, and --auto and --yes never apply
# a critical step. The siblings are stubs that record their arguments, and the
# diagnose output is canned, so nothing runs on the machine.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    dc_recording_stub lamboot-nvram
    dc_recording_stub grub2-mkconfig
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

# run_doctor FINDING... -- ARGS...: canned diagnose with the findings, then the doctor.
run_doctor() {
    local findings="[" first=1
    while [[ $# -gt 0 && "$1" != "--" ]]; do
        [[ $first -eq 1 ]] || findings+=","
        findings+="$1"; first=0; shift
    done
    findings+="]"
    shift
    dc_canned_diagnose "$findings"
    run --separate-stderr lamboot-doctor-driver "$@"
}

@test "text after a semicolon in a finding's command is never run" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate 'sudo lamboot-repair --fix-fstab; touch MARKER')
    run_doctor "$f" -- --auto --json
    [ ! -e MARKER ]
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "the schema's form of a fix, action as an argv array with risk beside it, is run like the object form" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate | jq -c '.remediation |= (.risk = .action.risk | .action = .action.argv)')
    echo "$f" | jq -e '(.remediation.action | type) == "array" and .remediation.risk == "moderate"' >/dev/null
    run_doctor "$f" -- --auto --json
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a command with no machine-readable action is only shown, never run" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '[]' moderate 'lamboot-repair --auto; touch MARKER')
    run_doctor "$f" -- --auto --json
    [ ! -e MARKER ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "an --offline value with shell characters reaches the siblings as one argument" {
    local f
    touch 'disk; touch MARKER'
    f=$(dc_finding boot_entries.count error fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --json --offline 'disk; touch MARKER'
    [ ! -e MARKER ]
    grep -qxF '[--auto][--yes][--offline][disk; touch MARKER]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
    grep -qxF -- '--offline disk; touch MARKER --json' "$BATS_TEST_TMPDIR/diagnose-args.log"
}

# canned_capcheck ACTIONS_JSON: a lamboot-capcheck stub whose audit has one
# failing check carrying those actions.
canned_capcheck() {
    jq -nc --argjson actions "$1" '{domains:[{name:"boot",checks:[{name:"boot.cfg",status:"fail",human:"h",remediation:"r",actions:$actions}]}],quirks_matched:[]}' \
        > "$BATS_TEST_TMPDIR/audit.json"
    dc_stub lamboot-capcheck "cat '$BATS_TEST_TMPDIR/audit.json'"
}

@test "a capcheck action keeps its quotes and spaces as separate arguments" {
    canned_capcheck '[{"kind":"run_command","argv":["grub2-mkconfig","-o","/boot/it'"'"'s a \"cfg\""],"risk":"safe","idempotent":true}]'
    run_doctor -- --auto --json
    grep -qxF '[-o][/boot/it'"'"'s a "cfg"]' "$BATS_TEST_TMPDIR/grub2-mkconfig.log"
}

@test "a diagnose finding that borrows a capcheck id still can't reach a package manager" {
    local f
    dc_recording_stub dnf
    f=$(dc_finding capcheck.domain.boot.cfg error fail '["dnf","reinstall","kernel"]' safe)
    run_doctor "$f" -- --auto --json
    [ ! -e "$BATS_TEST_TMPDIR/dnf.log" ]
}

@test "a command from a non-capcheck finding is not passed through to a package manager" {
    local f
    dc_recording_stub dnf
    f=$(dc_finding kernel.count error fail '["dnf","reinstall","kernel"]' moderate 'sudo dnf reinstall kernel || sudo apt install --reinstall linux-image-generic')
    run_doctor "$f" -- --auto --json
    [ ! -e "$BATS_TEST_TMPDIR/dnf.log" ]
}

@test "the doctor and the bridge have no eval" {
    local f
    for f in tools/lamboot-doctor lib/lamboot-capcheck-bridge.sh; do
        run bash -c 'grep -nE "(^|[^[:alnum:]_])eval[[:space:]]" "$1" | grep -vE "^[0-9]+:[[:space:]]*#"' _ "$BATS_TEST_DIRNAME/../$f"
        [ "$status" -eq 1 ]
    done
}

@test "--auto never applies a critical step and exits 2 while it is unresolved (T2-02)" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --json </dev/null
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    echo "$output" | jq -e '.actions_taken[] | select(.target == "bootloader.count" and .action == "doctor.step.declined")' >/dev/null
}

@test "--yes never applies a critical step either" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --yes --json </dev/null
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "--auto --yes --force together still leave a critical step unapplied" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --yes --force --json </dev/null
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "a critical step is applied when the typed confirmation arrives on stdin" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    dc_canned_diagnose "[$f]" "[]"
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver --json"
    [ "$status" -eq 0 ]
    grep -qx '\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a wrong word at the typed prompt leaves the critical step unapplied" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr bash -c "echo y | lamboot-doctor-driver --json"
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "--dry-run with a critical step asks nothing and runs nothing" {
    local f
    f=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --dry-run --json </dev/null
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    echo "$output" | jq -e '.dry_run == true' >/dev/null
}

@test "--auto never runs a capcheck package install, moderate or not" {
    canned_capcheck '[{"kind":"run_command","argv":["apt-get","install","-y","intel-microcode"],"risk":"moderate","idempotent":true}]'
    dc_recording_stub apt-get
    run_doctor -- --auto --json </dev/null
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/apt-get.log" ]
}

@test "--yes never runs a capcheck package install" {
    canned_capcheck '[{"kind":"run_command","argv":["apt-get","install","-y","intel-microcode"],"risk":"moderate","idempotent":true}]'
    dc_recording_stub apt-get
    run_doctor -- --yes --json </dev/null
    [ ! -e "$BATS_TEST_TMPDIR/apt-get.log" ]
}

@test "a capcheck package install runs after the typed confirmation" {
    canned_capcheck '[{"kind":"run_command","argv":["apt-get","install","-y","intel-microcode"],"risk":"moderate","idempotent":true}]'
    dc_recording_stub apt-get
    dc_canned_diagnose '[]'
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver --json --risk-limit moderate"
    grep -qx '\[install\]\[-y\]\[intel-microcode\]' "$BATS_TEST_TMPDIR/apt-get.log"
}

@test "doctor --json carries the diagnose findings it acted on and its exit code follows them (LAB-04)" {
    local f1 f2 f3
    f1=$(dc_finding vm.lamboot_crash_counter error fail '[]' moderate)
    f2=$(dc_finding bootloader.count critical fail '[]' moderate)
    f3=$(dc_finding boot_mode.uefi info pass '[]' none)
    run_doctor "$f1" "$f2" "$f3" -- --no-repair --json
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.summary.findings_by_severity.critical == 1 and .summary.findings_by_severity.error == 1' >/dev/null
    echo "$output" | jq -e '[.findings[].id] | index("vm.lamboot_crash_counter") != null and index("bootloader.count") != null' >/dev/null
    echo "$output" | jq -e '.actions_taken[] | select(.target == "vm.lamboot_crash_counter" and .action == "doctor.step.skipped")' >/dev/null
    printf '%s' "$output" | python3 -I -m json.tool >/dev/null
}

@test "a warning-only host exits 0 and an info-only host exits 3 (T2-13)" {
    local w i
    w=$(dc_finding fstab.dev_paths warning warn '[]' moderate)
    i=$(dc_finding boot_mode.uefi info pass '[]' none)
    run_doctor "$w" "$i" -- --no-repair --json
    [ "$status" -eq 0 ]
    run_doctor "$i" -- --no-repair --json
    [ "$status" -eq 3 ]
}

@test "doctor tells a user how many checks were skipped for lack of root" {
    local s
    s=$(jq -nc '{id:"bootloader.count",category:"bootloader",severity:"info",status:"skip",title:"t",message:"requires root: x",context:{reason:"requires root"},remediation:{}}')
    run_doctor "$s" -- --no-repair
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"1 check was skipped because it needs root"* ]]
}

@test "--risk-limit safe leaves a moderate step unapplied and --no-clean skips an ESP clean (T2-04)" {
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    run_doctor "$f" -- --auto --risk-limit safe --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -eq 2 ]
    f=$(dc_finding esp.free_space error fail '["lamboot-esp","clean","--apply"]' moderate)
    run_doctor "$f" -- --auto --no-clean --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
    run_doctor "$f" -- --auto --json
    # A clean step needs a word only the user types: shown, never run.
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

@test "--risk-limit is judged on what the doctor would run, not on the finding's own word" {
    local f
    f=$(dc_finding esp.free_space error fail '["lamboot-esp","clean","--apply"]' safe)
    run_doctor "$f" -- --auto --risk-limit safe --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

# lamboot-repair exits 3 when there's nothing left to repair, so a second run
# of it for a second finding read as a failed step.
repair_once_stub() {
    dc_stub lamboot-repair "{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/lamboot-repair.log'
[ \$(grep -c . '$BATS_TEST_TMPDIR/lamboot-repair.log') -gt 1 ] && exit 3; exit ${1:-0}"
}

@test "findings that one repair run answers run it once, and nothing is called failed" {
    repair_once_stub
    local a b
    a=$(dc_finding boot_entries.count error fail '["lamboot-repair"]' moderate)
    b=$(dc_finding esp.fallback_path error fail '["lamboot-repair"]' moderate)
    dc_canned_diagnose "[$a,$b]" '[]'
    run --separate-stderr lamboot-doctor-driver --auto --yes </dev/null
    [ "$(grep -c . "$BATS_TEST_TMPDIR/lamboot-repair.log")" -eq 1 ]
    [[ "$stderr" == *"2 applied, 0 manual, 0 failed"* ]]
    [ "$status" -eq 0 ]
}

@test "a repair run that leaves something behind isn't called failed, and the doctor exits 2" {
    repair_once_stub 2
    local a
    a=$(dc_finding boot_entries.count error fail '["lamboot-repair"]' moderate)
    dc_canned_diagnose "[$a]" '[]'
    run --separate-stderr lamboot-doctor-driver --auto --yes </dev/null
    [[ "$stderr" == *"left something unrepaired"* ]]
    [[ "$stderr" == *"1 applied, 0 manual, 0 failed"* ]]
    [ "$status" -eq 2 ]
}
