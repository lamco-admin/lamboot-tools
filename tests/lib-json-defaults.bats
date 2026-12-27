#!/usr/bin/env bats
# emit_finding with six arguments and record_action with four used to put a
# backslash into the JSON ("context":\{}), which isn't JSON.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    LAMBOOT_JSON=1
}

@test "emit_finding without a context or a remediation writes empty objects" {
    lbt_require_jq
    emit_finding a.b cat info pass "T" "M"
    run emit_json 0
    echo "$output" | jq -e '.findings[0].context == {} and .findings[0].remediation == {}' >/dev/null
}

@test "record_action without details writes an empty object" {
    lbt_require_jq
    record_action "do" "target" "ok"
    run emit_json 0
    echo "$output" | jq -e '.actions_taken[0].details == {}' >/dev/null
}
