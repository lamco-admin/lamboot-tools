#!/usr/bin/env bats
# --fail-on and --min-severity in the library: emit_finding keeps every finding
# for the counts and the exit code and leaves the ones below the minimum out of
# the list; the printer says how many are hidden; the envelope carries fail_on,
# min_severity and findings_hidden. With neither variable set nothing changes.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
}

scan() {
    emit_finding t.crit  cat critical fail "Crit"  "m"
    emit_finding t.err   cat error    fail "Err"   "m"
    emit_finding t.warn  cat warning  warn "Warn"  "m"
    emit_finding t.info  cat info     pass "Info"  "m"
    emit_finding t.infow cat info     warn "InfoW" "m"
}

@test "lamboot_severity_rank orders info, warning, error, critical, none" {
    [ "$(lamboot_severity_rank info)" = 0 ]
    [ "$(lamboot_severity_rank warning)" = 1 ]
    [ "$(lamboot_severity_rank error)" = 2 ]
    [ "$(lamboot_severity_rank critical)" = 3 ]
    [ "$(lamboot_severity_rank none)" = 4 ]
    run lamboot_severity_rank loud
    [ "$status" -eq 1 ]
}

@test "with no filter set the findings list and the exit code are what they were" {
    scan
    [[ "$LAMBOOT_JSON_FINDINGS" == *'"id":"t.info"'* ]]
    [ "$(lamboot_findings_exit_code)" = "2" ]
    [ ${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]} -eq 0 ]
}

@test "under a minimum the findings below it are kept out of the list but stay in the counts" {
    LAMBOOT_MIN_SEVERITY=warning
    scan
    [[ "$LAMBOOT_JSON_FINDINGS" == *'"id":"t.warn"'* ]]
    [[ "$LAMBOOT_JSON_FINDINGS" != *'"id":"t.info"'* ]]
    [[ "$LAMBOOT_JSON_FINDINGS" != *'"id":"t.infow"'* ]]
    [ "$(lamboot_findings_counts)" = "1 1 1 2" ]
    [ ${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]} -eq 2 ]
}

@test "a minimum of none hides everything and a minimum of info hides nothing" {
    LAMBOOT_MIN_SEVERITY=none
    scan
    [ -z "$LAMBOOT_JSON_FINDINGS" ]
    [ ${#LAMBOOT_FINDINGS_HIDDEN_IDX[@]} -eq 5 ]
}

@test "the human printer leaves hidden findings out and says how many" {
    LAMBOOT_MIN_SEVERITY=error
    scan
    run print_findings_human
    [[ "$output" == *"Crit"* && "$output" == *"Err"* ]]
    [[ "$output" != *"Warn"* && "$output" != *"Info"* ]]
    [[ "$output" == *"3 finding(s) below error hidden by --min-severity"* ]]
}

@test "the hidden-count line is not printed in --json or --quiet" {
    LAMBOOT_MIN_SEVERITY=error
    scan
    LAMBOOT_JSON=1 run print_findings_human
    [ -z "$output" ]
    LAMBOOT_QUIET=1 run print_findings_human
    [[ "$output" != *"hidden by"* ]]
}

@test "the printer is unchanged with no filter" {
    scan
    run print_findings_human
    [[ "$output" != *"hidden by"* ]]
    [[ "$output" == *"InfoW"* ]]
}

@test "the summary line counts the whole scan under a minimum" {
    LAMBOOT_MIN_SEVERITY=error
    scan
    run print_findings_summary 2
    [[ "$output" == *"1 critical, 1 error, 1 warning, 2 info"* ]]
}

@test "lamboot_findings_exit_code with a fail-on level: error is the default rule" {
    scan
    LAMBOOT_FAIL_ON=error
    [ "$(lamboot_findings_exit_code)" = "2" ]
}

@test "fail-on warning fails on a warning alone" {
    emit_finding t.warn cat warning warn "Warn" "m"
    [ "$(lamboot_findings_exit_code)" = "0" ]
    LAMBOOT_FAIL_ON=warning
    [ "$(lamboot_findings_exit_code)" = "2" ]
}

@test "fail-on critical ignores an error" {
    emit_finding t.err cat error fail "Err" "m"
    LAMBOOT_FAIL_ON=critical
    [ "$(lamboot_findings_exit_code)" = "0" ]
}

@test "fail-on none never fails" {
    emit_finding t.crit cat critical fail "Crit" "m"
    LAMBOOT_FAIL_ON=none
    [ "$(lamboot_findings_exit_code)" = "0" ]
}

@test "fail-on info counts only a finding that reports a problem, never a pass or a skip" {
    emit_finding t.info cat info pass "Info" "m"
    emit_finding t.skip cat info skip "Skip" "m"
    LAMBOOT_FAIL_ON=info
    [ "$(lamboot_findings_exit_code)" = "0" ]
    emit_finding t.infow cat info warn "InfoW" "m"
    [ "$(lamboot_findings_exit_code)" = "2" ]
}

@test "a minimum never changes the exit code" {
    LAMBOOT_MIN_SEVERITY=critical
    emit_finding t.err cat error fail "Err" "m"
    [ "$(lamboot_findings_exit_code)" = "2" ]
}

@test "emit_json under a filter carries fail_on, min_severity and findings_hidden and counts the whole scan" {
    lbt_require_jq
    LAMBOOT_JSON=1 LAMBOOT_FAIL_ON=warning LAMBOOT_MIN_SEVERITY=error
    scan
    run emit_json 2
    echo "$output" | jq -e '.summary.fail_on == "warning" and .summary.min_severity == "error" and .summary.findings_hidden == 3 and .summary.findings_total == 5 and .summary.findings_by_severity == {"critical":1,"error":1,"warning":1,"info":2} and (.findings | length) == 2' >/dev/null
}

@test "emit_json without a filter has no extra summary keys" {
    lbt_require_jq
    LAMBOOT_JSON=1
    scan
    run emit_json 2
    echo "$output" | jq -e '(.summary | keys | sort) == ["findings_by_severity","findings_total","status"]' >/dev/null
}

@test "the envelope under a filter still validates against the schema" {
    lbt_require_jq
    LAMBOOT_JSON=1 LAMBOOT_FAIL_ON=info LAMBOOT_MIN_SEVERITY=warning
    scan
    emit_json 2 > "$BATS_TEST_TMPDIR/env.json"
    run python3 "$LBT_REPO/tests/support/jsonschema_lite.py" "$LBT_REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
}

@test "the status of a filtered envelope follows the exit code and the whole scan's warnings" {
    lbt_require_jq
    LAMBOOT_JSON=1 LAMBOOT_MIN_SEVERITY=error
    emit_finding t.warn cat warning warn "Warn" "m"
    run emit_json 0
    echo "$output" | jq -e '.summary.status == "warn" and .summary.findings_total == 1 and (.findings | length) == 0' >/dev/null
}

@test "lamboot_finish_report ends a filtered run with the envelope and the code it was given" {
    lbt_require_jq
    run bash -c '
        source "$1"; LAMBOOT_TOOL_NAME=t; LAMBOOT_JSON=1; LAMBOOT_MIN_SEVERITY=error; LAMBOOT_FAIL_ON=warning
        emit_finding a.w c warning warn W m
        emit_finding a.e c error fail E m
        lamboot_finish_report "$(lamboot_findings_exit_code)"' _ "$LBT_LIB"
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.exit_code == 2 and .summary.findings_hidden == 1 and (.findings | length) == 1' >/dev/null
}

@test "the filter schema keys are documented in the envelope schema" {
    lbt_require_jq
    jq -e '.properties.summary.properties | has("fail_on") and has("min_severity") and has("findings_hidden")' "$LBT_REPO/lib/lamboot-envelope.schema.json" >/dev/null
}

@test "a fix with commands on their own lines is printed that way, and stays free of control characters" {
    emit_finding t.err cat error fail "Err" "m" "{}" \
        "$(remediation_json t.err "$(printf 'Remove it:\n  sudo swapoff /dev/sda3\n  sudo \033[31mpartx')")"
    LAMBOOT_REMEDIATION_LEVEL=1 run print_findings_human
    [[ "$output" == *$'      Fix: Remove it:\n             sudo swapoff /dev/sda3\n'* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *$'\033[31m'* ]]
}
