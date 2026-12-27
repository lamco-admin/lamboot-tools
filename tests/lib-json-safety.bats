#!/usr/bin/env bats
# Hostile strings and bad integers must never make --json invalid or reach the
# terminal as control sequences.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    LAMBOOT_JSON=1
    generate_run_id
}

@test "json_escape output passes jq for each of the 32 control characters" {
    lbt_require_jq
    local n h c s out
    for n in $(seq 1 31) 127; do
        printf -v h '%02x' "$n"
        printf -v c "\\x$h"
        s="a${c}b"
        out=$(printf '{"x":"%s"}' "$(json_escape "$s")" | jq -j .x)
        [ "$out" = "$s" ] || { echo "control $n did not round-trip" >&2; return 1; }
    done
}

@test "json_escape uses the short escapes for backspace, tab, newline, form feed, return" {
    [ "$(json_escape $'\b')" = '\b' ]
    [ "$(json_escape $'\t')" = '\t' ]
    [ "$(json_escape $'\n')" = '\n' ]
    [ "$(json_escape $'\f')" = '\f' ]
    [ "$(json_escape $'\r')" = '\r' ]
    [ "$(json_escape $'\e')" = '\u001b' ]
}

@test "json_escape keeps backslash, quote and UTF-8 text intact" {
    [ "$(json_escape 'a\b"c')" = 'a\\b\"c' ]
    [ "$(json_escape 'naïve — ok')" = 'naïve — ok' ]
}

@test "emit_json is valid JSON when a title, message and host carry an ESC OSC sequence" {
    lbt_require_jq
    emit_finding "kernel.x" "kernel" "warning" "warn" $'Kernel \e]0;PWNED\a missing' $'msg \e[2J' '{}' '{}'
    emit_json 0 | jq -e '.findings[0].title | contains("PWNED")' >/dev/null
}

@test "emit_finding escapes category, severity and status" {
    lbt_require_jq
    emit_finding "a.b" 'cat"x' 'sev"y' 'st"z' "t" "m" '{}' '{}'
    emit_json 0 | jq -e '.findings[0] | .category == "cat\"x" and .severity == "sev\"y" and .status == "st\"z"' >/dev/null
}

@test "emit_finding keeps the envelope valid when the context has a raw newline in a string" {
    lbt_require_jq
    emit_finding "a.b" "c" "info" "pass" "t" "m" $'{"path":"/boot/x\ny"}' '{}'
    emit_json 0 | jq -e '.findings[0].context.path == "/boot/x\ny"' >/dev/null
}

@test "emit_finding keeps the envelope valid when a caller left a quote unescaped in the context" {
    lbt_require_jq
    local esp='x"y'
    emit_finding "a.b" "c" "info" "pass" "t" "m" "{\"esp\":\"$esp\"}" '{}'
    emit_json 0 | jq -e '.findings[0].context.unparsed | contains("x")' >/dev/null
}

@test "emit_finding keeps the envelope valid for the zero-zero count bug (a newline between tokens)" {
    lbt_require_jq
    local mok_count
    mok_count=$(printf '0\n' | grep -c 'x' || printf '0')
    [ "$mok_count" = $'0\n0' ]
    emit_finding "secureboot.mok" "secureboot" "info" "pass" "t" "m" "{\"count\":$mok_count}" '{}'
    emit_json 0 | jq -e . >/dev/null
}

@test "with LAMBOOT_STRICT_JSON=1 an invalid context makes emit_finding fail loudly" {
    run --separate-stderr bash -c '
        source "$1"; LAMBOOT_STRICT_JSON=1
        emit_finding "a.b" "c" "info" "pass" "t" "m" "{\"count\":0
0}" "{}"
        echo not-reached' _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"a.b"* ]]
    [[ "$output" != *not-reached* ]]
}

@test "with LAMBOOT_STRICT_JSON=1 a valid context passes" {
    run bash -c 'source "$1"; LAMBOOT_STRICT_JSON=1; emit_finding "a.b" "c" "info" "pass" "t" "m" "{\"count\":0}" "{}"; echo reached' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [ "$output" = reached ]
}

@test "json_object builds valid JSON from strings, numbers and booleans" {
    lbt_require_jq
    local o
    o=$(json_object 'esp=/boot/"efi"' 'free_mb:=54' 'ok:=true' 'none:=null' $'name=a\nb')
    echo "$o" | jq -e '.esp == "/boot/\"efi\"" and .free_mb == 54 and .ok == true and .none == null and .name == "a\nb"' >/dev/null
}

@test "json_object rejects a raw value that is not a number, boolean, null or fragment" {
    run json_object 'n:=12abc'
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    run json_object 'noequals'
    [ "$status" -eq 1 ]
}

@test "as_int prints the integer and never a multi-line value" {
    [ "$(as_int 7)" = "7" ]
    [ "$(as_int $'0\n0')" = "0" ]
    [ "$(as_int $'3\n0')" = "3" ]
    [ "$(as_int ' 12 ')" = "12" ]
    [ "$(as_int abc)" = "0" ]
    [ "$(as_int "" 5)" = "5" ]
    [ "$(as_int -4)" = "-4" ]
}

@test "count_matches prints exactly one integer, with and without matches" {
    printf 'a\nb\na\n' > "$BATS_TEST_TMPDIR/f"
    [ "$(count_matches a "$BATS_TEST_TMPDIR/f")" = "2" ]
    [ "$(count_matches zzz "$BATS_TEST_TMPDIR/f")" = "0" ]
    [ "$(printf 'x\n' | count_matches zzz)" = "0" ]
    [ "$(count_matches a "$BATS_TEST_TMPDIR/missing")" = "0" ]
}

@test "terminal_safe replaces ESC, BEL, CR, DEL and the UTF-8 C1 controls" {
    [ "$(terminal_safe $'a\e[31mb')" = 'a?[31mb' ]
    [ "$(terminal_safe $'x\ay\rz\x7f')" = 'x?y?z?' ]
    [ "$(terminal_safe $'a\xc2\x9bb')" = 'a?b' ]
    [ "$(terminal_safe 'plain — text ✓')" = 'plain — text ✓' ]
}

@test "terminal_safe turns newline and tab into ? unless multiline is asked for" {
    [ "$(terminal_safe $'a\nb')" = 'a?b' ]
    [ "$(terminal_safe $'a\nb' multi)" = $'a\nb' ]
}

@test "die does not pass an escape sequence to the terminal" {
    run --separate-stderr bash -c 'source "$1"; die $'"'"'bad \e]0;PWNED\a name'"'" _ "$LBT_LIB"
    [ "$status" -eq 1 ]
    [[ "$stderr" != *$'\e'* ]]
    [[ "$stderr" == *"PWNED"* ]]
}

@test "lamboot_hostname never prints an empty string" {
    lbt_stub hostname 'exit 127'
    [ -n "$(lamboot_hostname)" ]
}

@test "the envelope host is filled when the hostname command does not exist" {
    lbt_require_jq
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/nobin:/usr/bin:/bin" bash -c '
        hash -r
        source "$1"; LAMBOOT_JSON=1; LAMBOOT_TOOL_NAME=t; emit_json 0' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.host | length > 0' >/dev/null
    [[ "$stderr" != *"command not found"* ]]
}

@test "lamboot_hostname falls back through /proc, /etc/hostname, uname and unknown" {
    LAMBOOT_HOSTNAME_PROC="$BATS_TEST_TMPDIR/none1" LAMBOOT_HOSTNAME_ETC="$BATS_TEST_TMPDIR/etc-host" \
        bash -c 'printf "from-etc\n" > "$LAMBOOT_HOSTNAME_ETC"; source "$1"; [ "$(lamboot_hostname)" = from-etc ]' _ "$LBT_LIB"
    printf 'from-proc\n' > "$BATS_TEST_TMPDIR/proc-host"
    LAMBOOT_HOSTNAME_PROC="$BATS_TEST_TMPDIR/proc-host" bash -c 'source "$1"; [ "$(lamboot_hostname)" = from-proc ]' _ "$LBT_LIB"
    LAMBOOT_HOSTNAME_PROC="$BATS_TEST_TMPDIR/none1" LAMBOOT_HOSTNAME_ETC="$BATS_TEST_TMPDIR/none2" \
        bash -c 'source "$1"; [ "$(lamboot_hostname)" = "$(uname -n)" ]' _ "$LBT_LIB"
    LAMBOOT_HOSTNAME_PROC="$BATS_TEST_TMPDIR/none1" LAMBOOT_HOSTNAME_ETC="$BATS_TEST_TMPDIR/none2" PATH="/nobin" \
        /bin/bash -c 'source "$1"; [ "$(lamboot_hostname)" = unknown ]' _ "$LBT_LIB"
}

@test "print_findings_human prints groups, markers and strips escapes from names" {
    LAMBOOT_JSON=0
    emit_finding "esp.a" "esp" "info" "pass" "Mounted" "ok" '{}' '{}'
    emit_finding "kernel.b" "kernel" "warning" "warn" $'Kernel \e]0;PWNED\a x' "msg" '{}' '{}'
    run print_findings_human
    [ "$status" -eq 0 ]
    [[ "$output" == *"esp:"* ]]
    [[ "$output" == *"✓"*"Mounted"* ]]
    [[ "$output" == *"⚠"*"PWNED"* ]]
    [[ "$output" != *$'\e'* ]]
}

@test "print_findings_human prints nothing in --json mode and hides info under --quiet" {
    emit_finding "esp.a" "esp" "info" "pass" "Mounted" "ok" '{}' '{}'
    run print_findings_human
    [ -z "$output" ]
    LAMBOOT_JSON=0; LAMBOOT_QUIET=1
    run print_findings_human
    [ -z "$output" ]
}

@test "a title containing },{ stays one finding in the human view" {
    LAMBOOT_JSON=0
    emit_finding "x.y" "cat" "warning" "warn" 'Name },{ "quoted"' "m" '{}' '{}'
    run print_findings_human
    [[ "$output" == *'Name },{ "quoted"'* ]]
}
