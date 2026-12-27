#!/usr/bin/env bats
# --json-schema prints one real draft 2020-12 schema; real output validates.

load support/helpers

SCHEMA_FILE="$BATS_TEST_DIRNAME/../lib/lamboot-envelope.schema.json"
CHECK="$BATS_TEST_DIRNAME/support/jsonschema_lite.py"

setup() {
    lbt_isolate_env
    lbt_need python3
}

@test "print_json_schema is valid JSON declaring draft 2020-12" {
    lbt_require_jq
    run bash -c 'source "$1"; print_json_schema' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '."$schema" == "https://json-schema.org/draft/2020-12/schema" and .type == "object" and (.required | index("findings"))' >/dev/null
}

@test "the embedded schema equals lib/lamboot-envelope.schema.json (run tests/support/embed-schema.py)" {
    run bash -c 'source "$1"; print_json_schema' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    diff <(printf '%s\n' "$output") "$SCHEMA_FILE"
}

@test "parse_common_flag --json-schema prints the schema and exits 0 even for a tool with the old stub branch" {
    run bash -c 'source "$1"; parse_common_flag --json-schema; echo not-reached' _ "$LBT_LIB"
    [ "$status" -eq 0 ]
    [[ "$output" == *'"$schema"'* ]]
    [[ "$output" != *not-reached* ]]
}

@test "every bash tool's --json-schema prints the real schema" {
    lbt_require_jq
    local t out
    for t in diagnose doctor esp migrate repair signing-keys uki-build backup; do
        out=$(LAMBOOT_LIB_DIR="$LBT_REPO/lib" "$LBT_REPO/tools/lamboot-$t" --json-schema 2>/dev/null)
        echo "$out" | jq -e '."$schema" == "https://json-schema.org/draft/2020-12/schema"' >/dev/null || {
            echo "lamboot-$t printed: $out" >&2; return 1; }
    done
}

@test "a real envelope with findings and actions validates against the schema" {
    lbt_load_lib
    LAMBOOT_JSON=1
    emit_finding "a.b" "cat" "warning" "warn" "T" "M" '{"k":1}' '{"summary":"s","command":"c","doc_url":"u"}'
    emit_finding "a.c" "cat" "info" "pass" "T" "M" '{}' '{}'
    record_action "x.y" "/dev/null" "ok" true '{}' null
    emit_json 0 > "$BATS_TEST_TMPDIR/env.json"
    run python3 "$CHECK" "$SCHEMA_FILE" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
}

@test "an envelope with a missing field or a bad severity fails validation" {
    lbt_load_lib
    LAMBOOT_JSON=1
    emit_finding "a.b" "cat" "loud" "warn" "T" "M" '{}' '{}'
    emit_json 0 > "$BATS_TEST_TMPDIR/bad.json"
    run python3 "$CHECK" "$SCHEMA_FILE" "$BATS_TEST_TMPDIR/bad.json"
    [ "$status" -eq 1 ]
    lbt_require_jq
    jq 'del(.backup_dir)' "$BATS_TEST_TMPDIR/bad.json" > "$BATS_TEST_TMPDIR/bad2.json"
    run python3 "$CHECK" "$SCHEMA_FILE" "$BATS_TEST_TMPDIR/bad2.json"
    [ "$status" -eq 1 ]
}

@test "the Python envelope schema equals the bash one" {
    run python3 -c '
import json, sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import envelope
print(json.dumps(envelope.schema(), sort_keys=True))' "$LBT_REPO/tools"
    [ "$status" -eq 0 ]
    local py="$output"
    run python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))' "$SCHEMA_FILE"
    [ "$output" = "$py" ]
}

@test "a Python envelope validates against the schema" {
    run python3 - "$LBT_REPO/tools" "$SCHEMA_FILE" "$CHECK" "$BATS_TEST_TMPDIR/py.json" <<'PY'
import json, subprocess, sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import envelope as e
doc = e.build(tool="lamboot-nvram", version="0.1.0", command="lamboot-nvram list", exit_code=0,
              findings=[e.Finding("nvram.x", "nvram", "info", "pass", "T", "M", {}, e.remediation("s"))],
              data={"a": 1})
json.dump(doc, open(sys.argv[4], "w"))
sys.exit(subprocess.call([sys.executable, sys.argv[3], sys.argv[2], sys.argv[4]]))
PY
    [ "$status" -eq 0 ]
}
