#!/usr/bin/env bats
# suggest_next_command: one command from the findings, never executed.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_STRICT_JSON=1
    LAMBOOT_JSON=0
    # Tests run as a normal user; the root case redefines this.
    _lamboot_is_root() { return 1; }
}

add() {
    # add ID SEVERITY STATUS REMEDIATION_JSON
    emit_finding "$1" "cat" "$2" "$3" "Title $1" "Message $1" '{}' "$4"
}

@test "shell_quote_argv leaves plain words alone and single-quotes the rest" {
    [ "$(shell_quote_argv lamboot-esp clean --label 'a b' "it's" 'x;y' '$(z)' '')" = "lamboot-esp clean --label 'a b' 'it'\\''s' 'x;y' '\$(z)' ''" ]
}

@test "shell_quote_argv keeps a newline inside quotes (exact argv)" {
    [ "$(shell_quote_argv a $'b\nc')" = "a 'b
c'" ]
}

@test "no findings: nothing printed, exit 3" {
    run suggest_next_command
    [ "$status" -eq 3 ]
    [ -z "$output" ]
}

@test "a warning and an error: the error's command, alone on one line" {
    add "esp.a" warning warn "$(remediation_json esp.a "S" "sudo lamboot-esp clean")"
    add "esp.b" error fail "$(remediation_json esp.b "S" "sudo lamboot-repair --auto")"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [ "$output" = "sudo lamboot-repair --auto" ]
}

@test "same severity: the lowest id wins" {
    add "z.last" error fail "$(remediation_json z.last "S" "sudo cmd-z")"
    add "a.first" error fail "$(remediation_json a.first "S" "sudo cmd-a")"
    add "m.mid" error fail "$(remediation_json m.mid "S" "sudo cmd-m")"
    run suggest_next_command
    [ "$output" = "sudo cmd-a" ]
}

@test "critical beats error beats warning" {
    add "a.w" warning warn "$(remediation_json a.w "S" "sudo cmd-w")"
    add "b.c" critical fail "$(remediation_json b.c "S" "sudo cmd-c")"
    add "c.e" error fail "$(remediation_json c.e "S" "sudo cmd-e")"
    run suggest_next_command
    [ "$output" = "sudo cmd-c" ]
}

@test "info findings and passes with a command do not count: exit 3" {
    add "a.i" info pass "$(remediation_json a.i "S" "sudo cmd-i")"
    add "b.w" warning pass "$(remediation_json b.w "S" "sudo cmd-w")"
    run suggest_next_command
    [ "$status" -eq 3 ]
    [ -z "$output" ]
}

@test "a finding without a command is not suggested; the next one with a command is" {
    add "a.none" critical fail '{}'
    add "b.cmd" warning warn "$(remediation_json b.cmd "S" "sudo cmd-b")"
    run suggest_next_command
    [ "$output" = "sudo cmd-b" ]
}

@test "remediation_json_argv builds an action array, a risk and a quoted command" {
    lbt_require_jq
    local r
    r=$(remediation_json_argv "esp.x" 'Free "space"' moderate lamboot-esp clean --label 'a b')
    echo "$r" | jq -e --arg u "$LAMBOOT_DOC_BASE/esp.x/" '
        .summary == "Free \"space\"" and .risk == "moderate" and .doc_url == $u
        and .action == ["lamboot-esp","clean","--label","a b"]
        and .command == "sudo lamboot-esp clean --label '"'"'a b'"'"'"' >/dev/null
}

@test "remediation_json_argv refuses a missing argv or a bad risk (exit 1, no output)" {
    run remediation_json_argv "esp.x" "S" safe
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run remediation_json_argv "esp.x" "S" reckless lamboot-esp
    [ "$status" -eq 1 ]
    [ -z "$output" ]
}

@test "an argv action is shell-quoted and prefixed with sudo when not root" {
    add "a.x" error fail "$(remediation_json_argv a.x "S" safe lamboot-esp clean --label 'a b; $(rm -rf /)')"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [ "$output" = "sudo lamboot-esp clean --label 'a b; \$(rm -rf /)'" ]
}

@test "as root there is no sudo, and a leading sudo in a text command is dropped" {
    _lamboot_is_root() { return 0; }
    add "a.x" error fail "$(remediation_json_argv a.x "S" safe lamboot-esp clean)"
    run suggest_next_command
    [ "$output" = "lamboot-esp clean" ]
    LAMBOOT_FINDING_ADVICE=()
    add "b.x" error fail "$(remediation_json b.x "S" "sudo lamboot-repair")"
    run suggest_next_command
    [ "$output" = "lamboot-repair" ]
}

@test "a text command is data: control characters are replaced, one line only" {
    add "a.x" error fail "$(remediation_json a.x "S" $'sudo cmd\e[2J\nsecond line')"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 1 ]
    [[ "$output" != *$'\e'* ]]
}

@test "suggest_next_command never runs what it prints" {
    local mark="$BATS_TEST_TMPDIR/ran"
    add "a.x" error fail "$(remediation_json_argv a.x "S" safe touch "$mark")"
    run suggest_next_command
    [ "$status" -eq 0 ]
    [ ! -e "$mark" ]
}

@test "a summary that contains the text \"command\":\" does not fool the parser" {
    add "a.x" error fail '{"summary":"x \"command\":\"evil\" y","command":"sudo good","doc_url":""}'
    run suggest_next_command
    [ "$output" = "sudo good" ]
}

@test "a command with escapes (quote, backslash, unicode) comes back unescaped" {
    add "a.x" error fail "$(remediation_json a.x "S" 'sudo echo "q" \ naïve')"
    run suggest_next_command
    [ "$output" = 'sudo echo "q" \ naïve' ]
}

@test "--suggest-next-command also makes the run a dry run (a changer must not change anything)" {
    parse_common_flag --suggest-next-command || true
    [ "$LAMBOOT_SUGGEST_NEXT" -eq 1 ]
    [ "$LAMBOOT_DRY_RUN" -eq 1 ]
}

@test "lamboot_finish_report in suggest mode prints the command only and exits 0" {
    add "a.x" error fail "$(remediation_json a.x "S" "sudo cmd-a")"
    LAMBOOT_SUGGEST_NEXT=1
    run --separate-stderr lamboot_finish_report 2
    [ "$status" -eq 0 ]
    [ "$output" = "sudo cmd-a" ]
}

@test "lamboot_finish_report in suggest mode with nothing to do exits 3" {
    LAMBOOT_SUGGEST_NEXT=1
    run lamboot_finish_report 0
    [ "$status" -eq 3 ]
    [ -z "$output" ]
}

# --with-remediation (the library part)

@test "print_findings_human is unchanged by default: no remediation lines" {
    add "a.x" warning warn "$(remediation_json a.x "Do the thing" "sudo cmd-a")"
    run print_findings_human
    [[ "$output" != *"cmd-a"* ]]
}

@test "level 1 shows remediation for warning and worse, not for passes or info" {
    LAMBOOT_REMEDIATION_LEVEL=1
    add "a.x" warning warn "$(remediation_json a.x "Do the thing" "sudo cmd-a")"
    add "b.x" info pass "$(remediation_json b.x "Nothing" "sudo cmd-b")"
    run print_findings_human
    [[ "$output" == *"Do the thing"* ]]
    [[ "$output" == *"sudo cmd-a"* ]]
    [[ "$output" == *"$LAMBOOT_DOC_BASE/a.x/"* ]]
    [[ "$output" != *"cmd-b"* ]]
}

@test "--with-remediation (level 2) shows remediation for every finding that has one" {
    parse_common_flag --with-remediation || true
    [ "$LAMBOOT_REMEDIATION_LEVEL" -eq 2 ]
    add "b.x" info pass "$(remediation_json b.x "Nothing" "sudo cmd-b")"
    run print_findings_human
    [[ "$output" == *"sudo cmd-b"* ]]
}

@test "remediation text in the human printer is passed through terminal_safe" {
    LAMBOOT_REMEDIATION_LEVEL=2
    add "a.x" warning warn "$(remediation_json a.x $'Sum\e[2Jmary' $'sudo c\e]0;x\a')"
    run print_findings_human
    [[ "$output" != *$'\e'* ]]
}

@test "--with-remediation fills an empty remediation of an info finding in the JSON" {
    lbt_require_jq
    LAMBOOT_JSON=1
    LAMBOOT_REMEDIATION_LEVEL=2
    emit_finding "b.x" "cat" info pass "T" "M" '{}' '{}'
    emit_json 0 | jq -e --arg u "$LAMBOOT_DOC_BASE/b.x/" '.findings[0].remediation.doc_url == $u and (.findings[0].remediation.summary | length > 0)' >/dev/null
}

@test "without the flag an empty remediation stays empty in the JSON" {
    lbt_require_jq
    LAMBOOT_JSON=1
    emit_finding "b.x" "cat" info pass "T" "M" '{}' '{}'
    emit_json 0 | jq -e '.findings[0].remediation == {}' >/dev/null
}

@test "the envelope schema allows remediation.action as an argv array and a risk" {
    lbt_require_jq
    LAMBOOT_JSON=1
    emit_finding "a.x" "cat" error fail "T" "M" '{}' "$(remediation_json_argv a.x "S" safe lamboot-esp clean)"
    emit_json 2 > "$BATS_TEST_TMPDIR/env.json"
    run python3 "$BATS_TEST_DIRNAME/support/jsonschema_lite.py" "$BATS_TEST_DIRNAME/../lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
    jq -e '.remediation.action' <<<"$(jq -c '.findings[0]' "$BATS_TEST_TMPDIR/env.json")" >/dev/null
}

@test "a remediation action that is a plain string fails validation" {
    lbt_require_jq
    LAMBOOT_JSON=1
    emit_finding "a.x" "cat" error fail "T" "M" '{}' '{"summary":"s","command":"c","doc_url":"u","action":"rm -rf /"}'
    emit_json 2 > "$BATS_TEST_TMPDIR/env.json"
    run python3 "$BATS_TEST_DIRNAME/support/jsonschema_lite.py" "$BATS_TEST_DIRNAME/../lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 1 ]
}
