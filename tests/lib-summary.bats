#!/usr/bin/env bats
# The closing summary line every tool can end with.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    LAMBOOT_JSON=0
}

add() { emit_finding "$1" "cat" "$2" "$3" "T $1" "M $1" '{}' '{}'; }

@test "lamboot_findings_counts prints critical error warning info, in that order" {
    add a critical fail; add b error fail; add c warning warn; add d warning warn; add e info pass
    [ "$(lamboot_findings_counts)" = "1 1 2 1" ]
}

@test "lamboot_findings_counts with no findings is four zeros" {
    [ "$(lamboot_findings_counts)" = "0 0 0 0" ]
}

@test "lamboot_findings_status is the worst status: fail over warn over pass" {
    [ "$(lamboot_findings_status)" = "pass" ]
    add a info pass
    [ "$(lamboot_findings_status)" = "pass" ]
    add b warning warn
    [ "$(lamboot_findings_status)" = "warn" ]
    add c error fail
    [ "$(lamboot_findings_status)" = "fail" ]
}

@test "lamboot_findings_status ignores skip when something else exists, and skip alone is skip" {
    add a info skip
    [ "$(lamboot_findings_status)" = "skip" ]
    add b info pass
    [ "$(lamboot_findings_status)" = "pass" ]
}

@test "lamboot_findings_exit_code is 2 for an error or critical, else 0" {
    [ "$(lamboot_findings_exit_code)" = "0" ]
    add a warning warn
    [ "$(lamboot_findings_exit_code)" = "0" ]
    add b error fail
    [ "$(lamboot_findings_exit_code)" = "2" ]
}

@test "print_findings_summary prints counts, the worst status and the exit code" {
    add a critical fail; add b warning warn; add c info pass
    run print_findings_summary 2
    [ "$status" -eq 0 ]
    [ "$output" = "Summary: 1 critical, 0 error, 1 warning, 1 info | status: fail | exit code: 2" ]
}

@test "print_findings_summary without an argument uses the default exit code" {
    add a warning warn
    run print_findings_summary
    [ "$output" = "Summary: 0 critical, 0 error, 1 warning, 0 info | status: warn | exit code: 0" ]
}

@test "print_findings_summary with nothing recorded still prints a line" {
    run print_findings_summary 0
    [ "$output" = "Summary: 0 critical, 0 error, 0 warning, 0 info | status: pass | exit code: 0" ]
}

@test "print_findings_summary prints nothing in --json mode" {
    LAMBOOT_JSON=1
    add a critical fail
    run print_findings_summary 2
    [ -z "$output" ]
}

@test "print_findings_summary under --quiet prints only when a warning or worse exists" {
    LAMBOOT_QUIET=1
    add a info pass
    run print_findings_summary 0
    [ -z "$output" ]
    add b warning warn
    run print_findings_summary 0
    [[ "$output" == Summary:* ]]
}

@test "print_findings_summary rejects an exit code that is not 0 to 8" {
    run print_findings_summary banana
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "lamboot_finish_report prints the findings, the summary line and exits with the code" {
    add a error fail
    run --separate-stderr lamboot_finish_report 2
    [ "$status" -eq 2 ]
    [[ "$output" == *"T a"* ]]
    [[ "$output" == *"Summary: 0 critical, 1 error, 0 warning, 0 info | status: fail | exit code: 2"* ]]
}

@test "lamboot_finish_report in --json mode prints only the envelope" {
    lbt_require_jq
    LAMBOOT_JSON=1
    add a error fail
    run --separate-stderr lamboot_finish_report 2
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.exit_code == 2 and (.findings | length) == 1' >/dev/null
}
