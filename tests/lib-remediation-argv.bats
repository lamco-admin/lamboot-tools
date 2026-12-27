#!/usr/bin/env bats
# remediation_json with an argv and a risk level, the form diagnose built for
# itself: remediation_json ID SUMMARY [COMMAND [RISK [ARGV...]]]. The three
# argument form is unchanged, and the old nested object form a producer may
# still write keeps working.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
}

@test "three arguments still give the three-field object" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "sudo lamboot-esp clean"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '(keys | sort) == ["command","doc_url","summary"] and .command == "sudo lamboot-esp clean"' >/dev/null
}

@test "with a risk and an argv it gives the argv form, action array and risk" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "" safe lamboot-repair --auto
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.action == ["lamboot-repair","--auto"] and .risk == "safe" and .command == "sudo lamboot-repair --auto"' >/dev/null
}

@test "the argv form is the same object remediation_json_argv builds" {
    [ "$(remediation_json esp.x "Fix it" "" moderate lamboot-repair --auto)" = "$(remediation_json_argv esp.x "Fix it" moderate lamboot-repair --auto)" ]
}

@test "an empty risk means moderate, as diagnose's own function did" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "" "" lamboot-repair
    echo "$output" | jq -e '.risk == "moderate"' >/dev/null
}

@test "a risk with no argv falls back to the text form" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "do the thing" safe
    echo "$output" | jq -e 'has("action") | not' >/dev/null
    echo "$output" | jq -e '.command == "do the thing"' >/dev/null
}

@test "a bad risk falls back to the text form instead of publishing an action" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "do the thing" extreme lamboot-repair
    echo "$output" | jq -e '(has("action") | not) and (.command == "do the thing")' >/dev/null
}

@test "words with spaces and quotes stay one element each in the action" {
    lbt_require_jq
    run remediation_json esp.x "Fix it" "" safe tool --name "a b" "it's"
    echo "$output" | jq -e '.action == ["tool","--name","a b","it'"'"'s"]' >/dev/null
}

@test "_remediation_json, the per-tool name, takes the same arguments" {
    [ "$(_remediation_json esp.x "Fix it" "" safe lamboot-repair)" = "$(remediation_json esp.x "Fix it" "" safe lamboot-repair)" ]
}

@test "emit_finding records an argv remediation and suggest_next_command quotes the argv" {
    emit_finding esp.x esp error fail "Broken" "msg" "{}" "$(remediation_json esp.x "Fix it" "" safe lamboot-repair --auto)"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-repair --auto" ]]
}

@test "the old nested object form (what the capcheck bridge writes) is still accepted, and its command text is what is suggested" {
    local old='{"summary":"Fix","command":"tpm2_clear","risk":"safe","doc_url":"u","action":{"argv":["tpm2_clear"],"risk":"safe"}}'
    emit_finding capcheck.x capcheck error fail "Broken" "msg" "{}" "$old"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [[ "$output" == *"tpm2_clear" ]]
}

@test "the old nested form fails the schema: the bridge has to move to the array form" {
    lbt_require_jq
    LAMBOOT_JSON=1
    emit_finding capcheck.x capcheck error fail "Broken" "msg" "{}" '{"summary":"Fix","command":"c","doc_url":"u","action":{"argv":["c"],"risk":"safe"}}'
    emit_json 2 > "$BATS_TEST_TMPDIR/env.json"
    run python3 "$LBT_REPO/tests/support/jsonschema_lite.py" "$LBT_REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -ne 0 ]
    [[ "$output" == *action* ]]
}
