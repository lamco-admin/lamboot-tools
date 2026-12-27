#!/usr/bin/env bats
# --json-schema names the tool: the schema a tool prints accepts that tool's
# envelope and refuses another tool's. The generic schema file is unchanged.

load support/helpers

CHECK="$BATS_TEST_DIRNAME/support/jsonschema_lite.py"

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "print_tool_schema names the tool in the title, the id and the tool property" {
    lbt_require_jq
    run print_tool_schema lamboot-esp
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.title == "lamboot-esp JSON envelope" and ."$id" == "urn:lamco:lamboot-tools:envelope:v1:lamboot-esp" and .properties.tool.const == "lamboot-esp" and ."$schema" == "https://json-schema.org/draft/2020-12/schema"' >/dev/null
}

@test "print_tool_schema refuses a name that isn't a tool name (exit 1, nothing printed)" {
    local bad
    for bad in "" 'a b' 'x"y' '../x' 'UPPER' $'a\nb'; do
        run print_tool_schema "$bad"
        [ "$status" -eq 1 ] || { echo "accepted [$bad]" >&2; return 1; }
        [ -z "$output" ]
    done
}

@test "the generic print_json_schema is unchanged" {
    run print_json_schema
    [[ "$output" == *'"title": "lamboot-tools JSON envelope"'* ]]
}

@test "a tool's --json-schema is its own schema" {
    lbt_require_jq
    run bash -c 'source "$1"; LAMBOOT_TOOL_NAME=lamboot-backup; parse_common_flag --json-schema' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.properties.tool.const == "lamboot-backup"' >/dev/null
}

@test "with no tool name set --json-schema prints the generic schema" {
    lbt_require_jq
    run bash -c 'source "$1"; parse_common_flag --json-schema' _ "$LBT_LIB"
    echo "$output" | jq -e '.properties.tool.const == null and .title == "lamboot-tools JSON envelope"' >/dev/null
}

@test "an envelope validates against its own tool's schema and fails another's" {
    LAMBOOT_JSON=1
    LAMBOOT_TOOL_NAME=lamboot-esp
    emit_finding "a.b" "cat" "info" "pass" "T" "M" '{}' '{}'
    emit_json 0 > "$BATS_TEST_TMPDIR/env.json"
    print_tool_schema lamboot-esp > "$BATS_TEST_TMPDIR/own.json"
    print_tool_schema lamboot-repair > "$BATS_TEST_TMPDIR/other.json"
    run python3 "$CHECK" "$BATS_TEST_TMPDIR/own.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
    run python3 "$CHECK" "$BATS_TEST_TMPDIR/other.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 1 ]
}

@test "every bash tool's --json-schema carries its own name" {
    lbt_require_jq
    local t src
    for t in tools/lamboot-diagnose tools/lamboot-doctor tools/lamboot-esp tools/lamboot-migrate tools/lamboot-repair \
             tools/lamboot-signing-keys tools/lamboot-uki-build tools/lamboot-backup pve/tools/lamboot-pve-setup \
             pve/tools/lamboot-pve-fleet pve/tools/lamboot-pve-migrate; do
        src="$LBT_REPO/$t"
        [ -x "$src" ] || continue
        LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 10 "$src" --json-schema 2>/dev/null | jq -e --arg n "${t##*/}" '.properties.tool.const == $n' >/dev/null \
            || { echo "$t: --json-schema doesn't name the tool" >&2; return 1; }
    done
}

@test "the Python schema() takes an optional tool name with the same result" {
    lbt_require_jq
    run python3 -c '
import json, sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import envelope
print(json.dumps(envelope.schema("lamboot-nvram"), sort_keys=True))' "$LBT_REPO/tools"
    echo "$output" | jq -e '.properties.tool.const == "lamboot-nvram" and .title == "lamboot-nvram JSON envelope"' >/dev/null
    print_tool_schema lamboot-nvram | jq -S . > "$BATS_TEST_TMPDIR/bash.json"
    echo "$output" | jq -S . > "$BATS_TEST_TMPDIR/py.json"
    cmp "$BATS_TEST_TMPDIR/bash.json" "$BATS_TEST_TMPDIR/py.json"
}

@test "the named schema differs from the generic one only in the three named places" {
    lbt_require_jq
    print_json_schema | jq -S . > "$BATS_TEST_TMPDIR/generic.json"
    print_tool_schema lamboot-esp | jq -S . > "$BATS_TEST_TMPDIR/named.json"
    run diff "$BATS_TEST_TMPDIR/generic.json" "$BATS_TEST_TMPDIR/named.json"
    [ "$(echo "$output" | grep -c '^[<>]')" -le 8 ]
    jq -e '."$defs".finding.required | length > 0' "$BATS_TEST_TMPDIR/named.json" >/dev/null
}
