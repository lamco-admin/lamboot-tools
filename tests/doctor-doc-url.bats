#!/usr/bin/env bats
# A manual step the doctor can't name a command for points at the finding's
# page, with the address printed. LABR-06: The line said "see remediation URL"
# and printed no URL.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

doctor_on() {
    dc_canned_diagnose "[$1]"
    run --separate-stderr lamboot-doctor-driver --auto </dev/null
}

@test "a finding with no command prints the address its remediation carries" {
    local f
    f=$(dc_finding kernel.count warning warn '[]' none | jq -c '.remediation.doc_url = "https://docs.test/findings/kernel.count/"')
    doctor_on "$f"
    [[ "$stderr" == *"https://docs.test/findings/kernel.count/"* ]]
    [[ "$stderr" != *"see remediation URL"* ]]
}

@test "a finding whose remediation has no address gets the library's address for its id" {
    local f
    f=$(dc_finding kernel.count warning warn '[]' none | jq -c 'del(.remediation.doc_url)')
    doctor_on "$f"
    [[ "$stderr" == *"/findings/kernel.count"* ]]
    [[ "$stderr" != *"see remediation URL"* ]]
}

@test "an address with a control character is printed safely" {
    local f
    f=$(dc_finding kernel.count warning warn '[]' none | jq -c '.remediation.doc_url = "https://docs.test/\u001b[31mred"')
    doctor_on "$f"
    [[ "$stderr" != *$'\x1b[31m'* ]]
}

@test "with one real finding, the checks that needed root are still said to have been skipped" {
    local f skipped
    f=$(dc_finding kernel.count warning warn '[]' none)
    skipped=$(dc_finding esp.fallback_path info skip '[]' none | jq -c '.context = {"reason":"requires root"}')
    dc_canned_diagnose "[$f,$skipped]"
    run --separate-stderr lamboot-doctor-driver --auto </dev/null
    [[ "$stderr" == *"1 check was skipped because it needs root"* ]]
}
