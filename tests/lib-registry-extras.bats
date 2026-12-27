#!/usr/bin/env bats
# The help registry: a literal pipe in an argument description, "root only for
# part of the work", and the maturity vocabulary the spec allows.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    lbt_load_lib
    source "$BATS_TEST_DIRNAME/../lib/lamboot-toolkit-help.sh"
    LAMBOOT_TOOL_NAME=demo-tool
    LAMBOOT_TOOL_VERSION=1.2.3
}

reg_pipe() {
    register_subcommand --name apply --category Repair --summary 'Apply' --syntax 'demo apply' \
        --arg '--risk-limit LEVEL:safe|moderate|destructive (default: moderate)' \
        --arg '--yes:Skip the prompt'
}

# ── a pipe in an argument ─────────────────────────────────────────────────

@test "an argument whose description holds a pipe is one argument in the JSON" {
    lbt_require_jq
    reg_pipe
    run dump_registry_json
    echo "$output" | jq -e '.subcommands[0].args == [{"name":"--risk-limit LEVEL","description":"safe|moderate|destructive (default: moderate)"},{"name":"--yes","description":"Skip the prompt"}]' >/dev/null
}

@test "the detail help prints the pipe argument once, with its pipes" {
    reg_pipe
    run print_subcommand_detail apply
    [[ "$output" == *"--risk-limit LEVEL  safe|moderate|destructive (default: moderate)"* ]]
    [[ "$output" == *"--yes"* ]]
}

@test "the record dump registry-to-man reads keeps one pipe between arguments and no pipe inside one" {
    reg_pipe
    run dump_registry_records
    local rec args
    rec=$(printf '%s\n' "$output" | awk '/^---REGISTRY-BEGIN---$/{f=1;next}/^---REGISTRY-END---$/{f=0}f')
    args=$(printf '%s' "$rec" | awk -F$'\x1f' '{print $6}')
    [ "$args" = "--risk-limit LEVEL:safe/moderate/destructive (default: moderate)|--yes:Skip the prompt" ]
}

@test "an argument without a pipe is stored exactly as before" {
    register_subcommand --name check --category D --summary S --syntax 'demo check' --arg '--esp PATH:ESP' --arg '--json:J'
    [[ "$LAMBOOT_HELP_REGISTRY" == *$'\x1f--esp PATH:ESP|--json:J\x1f'* ]]
}

@test "the Python twin keeps the pipe in the JSON and writes the same record form" {
    run python3 -I -c '
import sys, json
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import registry as r
s = [r.Subcommand(name="apply", category="Repair", summary="s", syntax="t",
     args=("--risk-limit LEVEL:safe|moderate|destructive (default: moderate)", "--yes:Skip"))]
d = json.loads(r.dump_json("t", "1", "0.9", s))
print(json.dumps(d["subcommands"][0]["args"]))
print(s[0].record().split("\x1f")[5])' "$BATS_TEST_DIRNAME/../tools"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == *'"description": "safe|moderate|destructive (default: moderate)"'* ]]
    [ "${lines[1]}" = "--risk-limit LEVEL:safe/moderate/destructive (default: moderate)|--yes:Skip" ]
}

# ── root for part of the work ─────────────────────────────────────────────

reg_when() {
    register_subcommand --name save --category Backup --summary 'Save' --syntax 'demo save' \
        --requires-root 'when:writing to the system store (/var/backups/lamboot)'
}

@test "--requires-root accepts when:TEXT and the JSON says false with the reason" {
    lbt_require_jq
    reg_when
    run dump_registry_json
    echo "$output" | jq -e '.subcommands[0].requires_root == false and .subcommands[0].requires_root_when == "writing to the system store (/var/backups/lamboot)"' >/dev/null
}

@test "a subcommand without it has no requires_root_when key, so the dump is what it was" {
    lbt_require_jq
    register_subcommand --name check --category D --summary S --syntax 'demo check' --requires-root true
    run dump_registry_json
    echo "$output" | jq -e '.subcommands[0] | (has("requires_root_when") | not) and .requires_root == true' >/dev/null
}

@test "the detail help states the condition" {
    reg_when
    run print_subcommand_detail save
    [[ "$output" == *"Requires root only when writing to the system store (/var/backups/lamboot)"* ]]
}

@test "the full listing tags it as root only for part, not as unprivileged" {
    reg_when
    run print_full_listing
    [[ "$output" == *"[root: part]"* ]]
}

@test "the record dump keeps true or false in the root field, so registry-to-man reads it as before" {
    reg_when
    run dump_registry_records
    local rec root
    rec=$(printf '%s\n' "$output" | awk '/^---REGISTRY-BEGIN---$/{f=1;next}/^---REGISTRY-END---$/{f=0}f')
    root=$(printf '%s' "$rec" | awk -F$'\x1f' '{print $10}')
    [ "$root" = "false" ]
}

@test "a value other than true, false or when:TEXT is refused" {
    run register_subcommand --name x --category D --summary S --syntax 'demo x' --requires-root maybe
    [ "$status" -eq 1 ]
    [[ "$output" == *"--requires-root"* ]]
}

@test "the registry schema accepts requires_root_when and the exit-7 harness treats the subcommand as not needing root" {
    lbt_require_jq
    reg_when
    dump_registry_json > "$BATS_TEST_TMPDIR/d.json"
    run python3 "$BATS_TEST_DIRNAME/support/jsonschema_lite.py" "$BATS_TEST_DIRNAME/support/registry.schema.json" "$BATS_TEST_TMPDIR/d.json"
    [ "$status" -eq 0 ]
    jq -e '[.subcommands[] | select(.requires_root == true)] | length == 0' "$BATS_TEST_TMPDIR/d.json" >/dev/null
}

@test "the Python twin writes when:TEXT in the record and requires_root_when in the JSON" {
    run python3 -I -c '
import sys, json
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import registry as r
s = [r.Subcommand(name="save", category="B", summary="s", syntax="t", requires_root_when="the system store")]
print(s[0].record().split("\x1f")[9])
d = json.loads(r.dump_json("t", "1", "0.9", s))["subcommands"][0]
print(d["requires_root"], d["requires_root_when"])' "$BATS_TEST_DIRNAME/../tools"
    [ "${lines[0]}" = "when:the system store" ]
    [ "${lines[1]}" = "False the system store" ]
}

# ── maturity ──────────────────────────────────────────────────────────────

@test "registry_maturity_valid accepts exactly stable, beta and experimental" {
    local m
    for m in stable beta experimental; do registry_maturity_valid "$m"; done
    for m in draft final alpha "" Stable "beta "; do
        run registry_maturity_valid "$m"
        [ "$status" -eq 1 ] || { echo "accepted [$m]" >&2; return 1; }
    done
}

@test "under LAMBOOT_STRICT_REGISTRY=1 register_subcommand refuses a maturity outside the vocabulary" {
    LAMBOOT_STRICT_REGISTRY=1
    run register_subcommand --name x --category D --summary S --syntax 'demo x' --maturity draft
    [ "$status" -eq 1 ]
    [[ "$output" == *"maturity"* && "$output" == *"draft"* ]]
    [ -z "$LAMBOOT_HELP_REGISTRY" ]
}

@test "without it the old tools still register what they always did" {
    register_subcommand --name x --category D --summary S --syntax 'demo x' --maturity draft
    [[ "$LAMBOOT_HELP_REGISTRY" == x* ]]
}

@test "every shipped bash tool registers only maturity values the spec allows, but the ones on the pending list" {
    lbt_require_jq
    local t src pending found
    for t in tools/lamboot-diagnose tools/lamboot-doctor tools/lamboot-esp tools/lamboot-migrate \
             tools/lamboot-repair tools/lamboot-signing-keys tools/lamboot-uki-build tools/lamboot-backup \
             pve/tools/lamboot-pve-setup pve/tools/lamboot-pve-fleet pve/tools/lamboot-pve-migrate; do
        src="$LBT_REPO/$t"
        [ -x "$src" ] || continue
        LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 10 "$src" --dump-registry > "$BATS_TEST_TMPDIR/d.json" 2>/dev/null </dev/null \
            || { echo "$t --dump-registry failed" >&2; return 1; }
        found=$(jq -r '[.subcommands[].maturity | select(. != "stable" and . != "beta" and . != "experimental")] | unique | join(",")' "$BATS_TEST_TMPDIR/d.json")
        pending=0
        grep -q "^${t##*/}[[:space:]]" "$BATS_TEST_DIRNAME/support/registry-maturity-pending.txt" && pending=1
        if [ -n "$found" ] && [ "$pending" -eq 0 ]; then
            echo "$t registers maturity $found, which the spec doesn't allow (stable, beta, experimental)" >&2; return 1
        fi
        if [ -z "$found" ] && [ "$pending" -eq 1 ]; then
            echo "$t has no bad maturity: remove it from registry-maturity-pending.txt" >&2; return 1
        fi
    done
}

@test "the maturity vocabulary is the spec's: the spec lists stable, beta and experimental" {
    lbt_dev_only docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    grep -q 'maturity. (stable | beta | experimental)' "$LBT_REPO/docs/SPEC-LAMBOOT-TOOLKIT-V1.md"
}

@test "the Python registry refuses a maturity outside the vocabulary when asked to validate" {
    run python3 -I -c '
import sys
sys.path.insert(0, sys.argv[1])
from lamboot_toolkit import registry as r
good = [r.Subcommand(name="a", category="c", summary="s", syntax="t", maturity="beta")]
bad = [r.Subcommand(name="b", category="c", summary="s", syntax="t", maturity="draft")]
print(r.validate(good))
print(r.validate(bad))' "$BATS_TEST_DIRNAME/../tools"
    [ "${lines[0]}" = "[]" ]
    [[ "${lines[1]}" == *"draft"* ]]
}
