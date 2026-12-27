#!/usr/bin/env bats
# A check that didn't run doesn't get the pass tick in the text list.

setup() { REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"; }

list() {
    bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; LAMBOOT_JSON=0
        emit_finding demo.a cat info skip "$2" "needs root" "" "" >/dev/null 2>&1
        print_findings_human' _ "$REPO" "$1"
}

@test "a skipped finding is marked with a dash and says Skipped" {
    run list "Firmware entries"
    [[ "$output" == *"- Skipped: Firmware entries"* ]]
    [[ "$output" != *"✓"* ]]
}

@test "a title that already says skipped isn't prefixed again" {
    run list "Firmware check skipped"
    [[ "$output" == *"- Firmware check skipped"* ]]
    [[ "$output" != *"Skipped: "* ]]
}
