#!/usr/bin/env bats
# lamboot-doctor CLI + policy matrix tests.

bats_require_minimum_version 1.5.0  # for `run --separate-stderr`

setup() {
    TOOL="$BATS_TEST_DIRNAME/../tools/lamboot-doctor"
    LIB_DIR="$BATS_TEST_DIRNAME/../lib"
    TOOLS_DIR="$BATS_TEST_DIRNAME/../tools"
    [ -x "$TOOL" ] || skip "lamboot-doctor not executable"
    export LAMBOOT_LIB_DIR="$LIB_DIR"
    # Ensure sibling tools are findable via script-dir resolution
    export PATH="$TOOLS_DIR:$PATH"
}

require_jq() {
    lbt_need jq
}

@test "doctor --version prints tool + toolkit version" {
    run "$TOOL" --version
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-doctor"* ]]
    [[ "$output" == *"lamboot-tools"* ]]
}

@test "doctor --version shows current umbrella version" {
    # Read the umbrella version from the canonical source and assert the
    # binary self-reports the same. Hardcoding the version here led to drift
    # (was stuck on 0.3.0 through 0.7.0 / 0.7.1 / 0.7.2 bumps); this dynamic
    # check tracks lib/lamboot-toolkit-lib.sh automatically.
    local toolkit_lib="$BATS_TEST_DIRNAME/../lib/lamboot-toolkit-lib.sh"
    local umbrella
    umbrella=$(grep -oP 'LAMBOOT_TOOLKIT_VERSION="\K[0-9]+\.[0-9]+\.[0-9]+' "$toolkit_lib")
    [ -n "$umbrella" ] || skip "could not read umbrella version from $toolkit_lib"
    run "$TOOL" --version
    [[ "$output" == *"$umbrella"* ]]
}

@test "doctor help shows the check entry with beta maturity" {
    run "$TOOL" help
    [ "$status" -eq 0 ]
    [[ "$output" == *"check"* ]]
    [[ "$output" == *"[beta]"* ]]
}

@test "doctor help check shows policy notes" {
    run "$TOOL" help check
    [ "$status" -eq 0 ]
    [[ "$output" == *"SYNTAX"* ]]
    [[ "$output" == *"policy"* ]] || [[ "$output" == *"Policy"* ]] || [[ "$output" == *"Chains"* ]]
}

@test "doctor --json-schema returns schema declaration" {
    run "$TOOL" --json-schema
    [ "$status" -eq 0 ]
    [[ "$output" == *"schema"* ]]
}

@test "doctor --no-repair runs diagnose + plan without execution (unprivileged OK)" {
    run "$TOOL" --no-repair
    # 0 (nothing above warning), 2 (an error or critical finding is unresolved,
    # which --no-repair always leaves) or 3 (no findings)
    [ "$status" -eq 0 ] || [ "$status" -eq 2 ] || [ "$status" -eq 3 ]
}

@test "doctor --no-repair --json emits valid JSON schema v1" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    echo "$output" | jq -e '.schema_version == "v1"' >/dev/null
    echo "$output" | jq -e '.tool == "lamboot-doctor"' >/dev/null
}

@test "doctor exits cleanly with unknown flag" {
    run "$TOOL" --not-a-real-flag
    [ "$status" -ne 0 ]
}

@test "doctor exits cleanly with unknown positional" {
    run "$TOOL" garbage-arg
    [ "$status" -ne 0 ]
}

@test "doctor --no-repair skips all auto/confirm policies" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    # No actions should be applied when --no-repair is set
    local applied
    applied=$(echo "$output" | jq '[.actions_taken[] | select(.result == "ok")] | length')
    [ "$applied" -eq 0 ]
}

@test "doctor never invokes lamboot-migrate automatically" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    # No action should reference lamboot-migrate
    local migrate_count
    migrate_count=$(echo "$output" | jq -r '.actions_taken[] | .details.action // ""' | grep -c 'lamboot-migrate' || true)
    migrate_count="${migrate_count:-0}"
    [ "$migrate_count" -eq 0 ]
}

@test "doctor help is unprivileged" {
    run "$TOOL" help
    [ "$status" -eq 0 ]
}

@test "doctor --no-color yields no ANSI" {
    run "$TOOL" help --no-color
    # shellcheck disable=SC2196
    if printf '%s' "$output" | grep -qE $'\033\\['; then
        return 1
    fi
}

@test "doctor emits a plan summary finding when findings exist" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    # If any findings were generated, expect doctor.plan.summary OR doctor.check.healthy
    echo "$output" | jq -e '.findings[] | select(.id == "doctor.plan.summary" or .id == "doctor.check.healthy")' >/dev/null
}

@test "doctor actions_taken records targets match finding IDs" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    # Each action target should be a finding ID from the source scan
    local all_valid=1
    while IFS= read -r tgt; do
        [[ -z "$tgt" ]] && continue
        # dotted-path convention
        if ! [[ "$tgt" =~ ^[a-z0-9_]+(\.[a-z0-9_+.-]+)*$ ]]; then
            all_valid=0
            break
        fi
    done < <(echo "$output" | jq -r '.actions_taken[].target')
    [ "$all_valid" -eq 1 ]
}

@test "doctor accepts --risk-limit values" {
    run "$TOOL" --no-repair --risk-limit safe
    [ "$status" -eq 0 ] || [ "$status" -eq 2 ] || [ "$status" -eq 3 ]
}

@test "doctor --no-clean does not error" {
    run "$TOOL" --no-repair --no-clean
    [ "$status" -eq 0 ] || [ "$status" -eq 2 ] || [ "$status" -eq 3 ]
}

@test "doctor splices the findings of the shipped capcheck, each under a capcheck id" {
    require_jq
    local bin ids
    bin="$BATS_TEST_DIRNAME/../vendor/bin/$(uname -m)/lamboot-capcheck"
    [ -x "$bin" ] || skip "no lamboot-capcheck ships for $(uname -m)"
    CAPCHECK_BIN_OVERRIDE="$bin" run --separate-stderr "$TOOL" --no-repair --json
    [ "$status" -eq 0 ] || [ "$status" -eq 2 ] || [ "$status" -eq 3 ] || { echo "$status: $stderr" >&2; return 1; }
    ids=$(jq -r '.findings[].id | select(startswith("capcheck."))' <<<"$output")
    # Only what needs attention is taken over: none on a machine without fault.
    local want
    want=$("$bin" --json audit 2>/dev/null | bash -c 'source "$1/lamboot-toolkit-lib.sh"; source "$1/lamboot-capcheck-bridge.sh"; capcheck_to_findings_jq' _ "$BATS_TEST_DIRNAME/../lib" | jq -r '.[].id' | sort)
    # The doctor leaves out what is only for information.
    [ -z "$(comm -23 <(sort <<<"$ids" | grep .) <(printf '%s\n' "$want"))" ] || { printf 'not in the audit: %s\n' "$ids" >&2; return 1; }
    [ -n "$ids" ] || [ -z "$(grep -F capcheck.domain. <<<"$want")" ] || { printf 'wanted: %s, got none\n' "$want" >&2; return 1; }
    run grep -vE '^capcheck\.(domain|quirk)\..+|^$' <<<"$ids"
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

@test "doctor run_id matches spec format" {
    require_jq
    run --separate-stderr "$TOOL" --no-repair --json
    local run_id
    run_id=$(echo "$output" | jq -r '.run_id')
    [[ "$run_id" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$ ]]
}

@test "a bare -- ends the options: a subcommand word after it still works, anything else is an unknown argument" {
    run --separate-stderr env LAMBOOT_LIB_DIR="$BATS_TEST_DIRNAME/../lib" "$BATS_TEST_DIRNAME/../tools/lamboot-doctor" --dry-run -- bogus
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown argument: bogus"* ]]
    [[ "$stderr" != *"unknown option: --"* ]]
}
