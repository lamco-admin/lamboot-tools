#!/usr/bin/env bats
# Every confirmation the doctor asks, and the unattended form of each. stdin is
# closed inside the quoted command, as a cron job or a pipeline leaves it.
#
# | Prompt                                   | 0.9.2                         | Now                                             |
# | "Continue with plan"                     | answered by --yes and --auto  | the same                                        |
# | "Apply fix for [sev] id" (error step)    | answered by --yes and --auto  | the same                                        |
# | the same, critical or destructive        | a typed yes (--auto text)     | a typed word no flag answers; stdin closed: no  |
# | clean --apply, "CLEAN ESP/NVRAM"         | answered by --yes             | answered by --yes (confirm_explicit), --auto no |
# | the workers of clean and restore         | esp got --yes; nvram asked    | get --yes when the user gave --yes, else the    |
# |                                          |                               | user's terminal, else exit 5 and a listed step  |
# lamboot-toolkit asks nothing.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/junk"
    dc_doctor_overrides
    cat >> "$DC_OVERRIDES" <<OVR
detect_esp() { printf '%s' '$ESP'; }
OVR
    dc_driver lamboot-doctor "$DC_OVERRIDES"
    dc_recording_stub lamboot-repair
    ERR=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    CRIT=$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)
}

worker() {
    dc_stub "$1" "if [ \"\$1 \$2\" = 'clean --json' ]; then echo '{}'; exit 0; fi
{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/$1.log'
cat > '$BATS_TEST_TMPDIR/$1.stdin'
exit ${2:-0}"
}

@test "the plan question and a routine step are answered by --yes, with stdin closed" {
    dc_canned_diagnose "[$ERR]"
    run --separate-stderr bash -c 'lamboot-doctor-driver --yes <&-'
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "the same step under --auto alone is applied with stdin closed" {
    dc_canned_diagnose "[$ERR]"
    run --separate-stderr bash -c 'lamboot-doctor-driver --auto <&-'
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a critical step is not applied by --yes or --auto, and stdin closed is a refusal" {
    dc_canned_diagnose "[$CRIT]"
    run --separate-stderr bash -c 'lamboot-doctor-driver --yes --auto <&-'
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -ne 0 ]
}

@test "clean --apply --yes is answered, with stdin closed, and the workers get --yes" {
    worker lamboot-nvram
    worker lamboot-esp
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 0 ]
    grep -qx '\[clean\]\[--apply\]\[--backup-dir\]\[.*/bk/nvram\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    [ ! -s "$BATS_TEST_TMPDIR/lamboot-nvram.stdin" ]
}

@test "clean --apply without --yes isn't answered by --auto or a closed stdin, and nothing runs" {
    worker lamboot-nvram
    worker lamboot-esp
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --auto --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 5 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-nvram.log" ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

@test "clean --apply answered by a typed word leaves the workers to ask on the user's terminal" {
    worker lamboot-nvram 5
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver clean --apply --only nvram --backup-dir '$BATS_TEST_TMPDIR/bk'"
    ! grep -q -- '--yes' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    [[ "$stderr" == *"sudo lamboot-nvram clean --apply --backup-dir"* ]]
    [[ "$stderr" != *"--yes"* ]]
}

@test "restore --yes passes the answer to the nvram worker, and restore without it doesn't" {
    worker lamboot-nvram
    mkdir -p "$BATS_TEST_TMPDIR/bk/nvram"
    echo '{}' > "$BATS_TEST_TMPDIR/bk/MANIFEST.json"
    run --separate-stderr bash -c "lamboot-doctor-driver restore --yes --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    grep -q -- '\[restore\]\[--apply\].*\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    rm -f "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    run --separate-stderr bash -c "lamboot-doctor-driver restore --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    ! grep -q -- '--yes' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
}

@test "lamboot-toolkit asks no question" {
    ! grep -nE '\bconfirm(_[a-z]+)?\b|read -r -p|read -p' "$DC_REPO/tools/lamboot-toolkit"
}
