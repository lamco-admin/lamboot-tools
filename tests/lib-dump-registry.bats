#!/usr/bin/env bats
# --dump-registry: the help registry as JSON, for every tool.

load support/helpers

SCHEMA="$BATS_TEST_DIRNAME/support/registry.schema.json"
CHECK="$BATS_TEST_DIRNAME/support/jsonschema_lite.py"
HELP="$BATS_TEST_DIRNAME/../lib/lamboot-toolkit-help.sh"

setup() {
    lbt_isolate_env
    lbt_load_lib
    source "$HELP"
    LAMBOOT_HELP_REGISTRY=""
    LAMBOOT_TOOL_NAME=demo-tool
    LAMBOOT_TOOL_VERSION=1.2.3
}

reg_demo() {
    register_subcommand --name check --alias c --alias chk --category Diagnostics \
        --summary 'Run "the" check' --syntax 'demo check [--esp PATH]' \
        --arg '--esp PATH:ESP mount point' --arg '--json:Machine output' \
        --example 'sudo demo check' --example 'demo check --json | jq .findings' \
        --notes 'Line one.' --offline-capable true --requires-root false \
        --see-also demo-fix --see-also demo-other --doc-url 'https://example.org/x' --maturity beta
    register_subcommand --name fix --category Repair --summary 'Fix it' --syntax 'demo fix' \
        --offline-capable false --requires-root true
}

@test "dump_registry_json is valid JSON naming the tool and versions" {
    lbt_require_jq
    reg_demo
    run dump_registry_json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.schema_version == "v1" and .tool == "demo-tool" and .version == "1.2.3" and .toolkit_version == "'"$LAMBOOT_TOOLKIT_VERSION"'"' >/dev/null
}

@test "dump_registry_json carries every field with its real type" {
    lbt_require_jq
    reg_demo
    dump_registry_json > "$BATS_TEST_TMPDIR/d.json"
    jq -e '
        .subcommands[0] as $s
        | ($s.name == "check") and ($s.aliases == ["c","chk"]) and ($s.category == "Diagnostics")
        and ($s.summary == "Run \"the\" check")
        and ($s.args == [{"name":"--esp PATH","description":"ESP mount point"},{"name":"--json","description":"Machine output"}])
        and ($s.offline_capable == true) and ($s.requires_root == false)
        and ($s.see_also == ["demo-fix","demo-other"]) and ($s.maturity == "beta")
        and ($s.doc_url == "https://example.org/x")
        and (.subcommands[1].requires_root == true) and (.subcommands[1].offline_capable == false)' "$BATS_TEST_TMPDIR/d.json" >/dev/null
}

@test "an example that contains a single pipe stays one example" {
    lbt_require_jq
    reg_demo
    run dump_registry_json
    echo "$output" | jq -e '.subcommands[0].examples == ["sudo demo check","demo check --json | jq .findings"]' >/dev/null
}

@test "the detail help also keeps a single-pipe example whole" {
    reg_demo
    run print_subcommand_detail check
    [[ "$output" == *"  demo check --json | jq .findings"* ]]
}

@test "dump_registry_json validates against the registry schema" {
    reg_demo
    dump_registry_json > "$BATS_TEST_TMPDIR/d.json"
    run python3 "$CHECK" "$SCHEMA" "$BATS_TEST_TMPDIR/d.json"
    [ "$status" -eq 0 ]
}

@test "an empty registry is an empty list, not an error" {
    lbt_require_jq
    run dump_registry_json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.subcommands == []' >/dev/null
}

@test "hostile text in a summary cannot break the JSON" {
    lbt_require_jq
    register_subcommand --name x --summary $'quote " back \\ esc \e[2J tab\t' --syntax 'demo x'
    run dump_registry_json
    echo "$output" | jq -e '.subcommands[0].summary | contains("quote")' >/dev/null
}

@test "a schema check rejects a dump with a bad maturity or a missing field" {
    reg_demo
    dump_registry_json | jq '.subcommands[0].maturity = "final"' > "$BATS_TEST_TMPDIR/bad.json"
    run python3 "$CHECK" "$SCHEMA" "$BATS_TEST_TMPDIR/bad.json"
    [ "$status" -eq 1 ]
    dump_registry_json | jq 'del(.subcommands[0].summary)' > "$BATS_TEST_TMPDIR/bad2.json"
    run python3 "$CHECK" "$SCHEMA" "$BATS_TEST_TMPDIR/bad2.json"
    [ "$status" -eq 1 ]
}

@test "dump_registry_records keeps the intermediate format registry-to-man reads" {
    reg_demo
    run dump_registry_records
    [ "${lines[0]}" = "TOOL_NAME=demo-tool" ]
    [ "${lines[1]}" = "TOOL_VERSION=1.2.3" ]
    [ "${lines[3]}" = "---REGISTRY-BEGIN---" ]
    [ "${lines[-1]}" = "---REGISTRY-END---" ]
}

@test "parse_common_flag --dump-registry prints the JSON and exits 0" {
    lbt_require_jq
    run bash -c '
        source "$1"; source "$2"
        LAMBOOT_TOOL_NAME=demo-tool
        _register_subcommands() { register_subcommand --name a --summary s --syntax "demo a"; }
        parse_common_flag --dump-registry
        echo not-reached' _ "$LBT_LIB" "$HELP"
    [ "$status" -eq 0 ]
    [[ "$output" != *not-reached* ]]
    echo "$output" | jq -e '.subcommands[0].name == "a"' >/dev/null
}

@test "parse_common_flag --dump-registry=records prints the record envelope" {
    run bash -c '
        source "$1"; source "$2"
        LAMBOOT_TOOL_NAME=demo-tool
        _register_subcommands() { register_subcommand --name a --summary s --syntax "demo a"; }
        parse_common_flag --dump-registry=records' _ "$LBT_LIB" "$HELP"
    [[ "$output" == *"---REGISTRY-BEGIN---"* ]]
}

@test "every shipped bash tool's --dump-registry is JSON that validates, and lists every --name in its source" {
    lbt_require_jq
    local t src n listed
    for t in tools/lamboot-diagnose tools/lamboot-doctor tools/lamboot-esp tools/lamboot-migrate \
             tools/lamboot-repair tools/lamboot-signing-keys tools/lamboot-uki-build tools/lamboot-backup \
             tools/lamboot-toolkit pve/tools/lamboot-pve-setup pve/tools/lamboot-pve-fleet pve/tools/lamboot-pve-migrate; do
        src="$LBT_REPO/$t"
        [ -x "$src" ] || continue
        if grep -q "^${t##*/}[[:space:]]" "$BATS_TEST_DIRNAME/support/registry-dump-pending.txt"; then
            # The dispatcher does not pass flags to parse_common_flag yet (W5).
            if LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 10 "$src" --dump-registry >/dev/null 2>&1 </dev/null; then
                echo "$t answers --dump-registry: remove it from registry-dump-pending.txt" >&2; return 1
            fi
            continue
        fi
        LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 10 "$src" --dump-registry > "$BATS_TEST_TMPDIR/d.json" 2>"$BATS_TEST_TMPDIR/err" </dev/null \
            || { echo "$t --dump-registry failed: $(head -2 "$BATS_TEST_TMPDIR/err")" >&2; return 1; }
        # doctor registers --maturity "draft", which is not in the spec's
        # vocabulary (stable, beta, experimental). Its owner is listed; the
        # entry must go once the tool is fixed.
        if grep -q "^${t##*/}[[:space:]]" "$BATS_TEST_DIRNAME/support/registry-maturity-pending.txt"; then
            jq -e 'any(.subcommands[]; .maturity == "draft")' "$BATS_TEST_TMPDIR/d.json" >/dev/null \
                || { echo "$t no longer uses draft: remove it from registry-maturity-pending.txt" >&2; return 1; }
            jq '(.subcommands[] | select(.maturity == "draft") | .maturity) = "experimental"' "$BATS_TEST_TMPDIR/d.json" > "$BATS_TEST_TMPDIR/d2.json"
            mv "$BATS_TEST_TMPDIR/d2.json" "$BATS_TEST_TMPDIR/d.json"
        fi
        python3 "$CHECK" "$SCHEMA" "$BATS_TEST_TMPDIR/d.json" || { echo "$t: dump does not validate" >&2; return 1; }
        jq -e --arg t "${t##*/}" '.tool == $t' "$BATS_TEST_TMPDIR/d.json" >/dev/null || { echo "$t: wrong tool name" >&2; return 1; }
        n=$(grep -cE '^\s*--name "' "$src" || true)
        listed=$(jq '.subcommands | length' "$BATS_TEST_TMPDIR/d.json")
        [ "$n" -eq "$listed" ] || { echo "$t: $n --name entries, $listed in the dump" >&2; return 1; }
    done
}

@test "the Python registry module prints the same JSON shape" {
    lbt_require_jq
    run python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import registry as r
subs = [r.Subcommand(name="check", category="Diag", summary="s", syntax="t check",
        args=("--esp PATH:ESP mount",), examples=("t check | jq .",), offline_capable=False,
        requires_root=True, see_also=("t-fix",), aliases=("c",))]
sys.stdout.write(r.dump_json("t", "1.0", "0.9.2", subs))' "$LBT_REPO/tools"
    [ "$status" -eq 0 ]
    echo "$output" > "$BATS_TEST_TMPDIR/p.json"
    python3 "$CHECK" "$SCHEMA" "$BATS_TEST_TMPDIR/p.json"
    jq -e '.subcommands[0].args == [{"name":"--esp PATH","description":"ESP mount"}] and .subcommands[0].requires_root == true' "$BATS_TEST_TMPDIR/p.json" >/dev/null
}
