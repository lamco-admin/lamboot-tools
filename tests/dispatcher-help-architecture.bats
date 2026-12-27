#!/usr/bin/env bats
# The dual help architecture for lamboot-diagnose, lamboot-doctor and the suite
# entry point lamboot-toolkit: `--help` (terse), `help`, `help <subcommand>` for
# every subcommand, a complete registry entry for each, the dump agreeing with
# both depths, and `lamboot-toolkit help ...` reaching every tool of the suite.
# The audit script prints one line per gap; no output is no gap.

bats_require_minimum_version 1.5.0

load support/dev-only

setup() {
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    AUDIT="$REPO/tests/support/diag-doctor-toolkit-help-audit.py"
    export LAMBOOT_LIB_DIR="$REPO/lib" TMPDIR="$BATS_TEST_TMPDIR" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR"
}

audit() {
    run --separate-stderr python3 -I "$AUDIT" "$REPO" "$1"
    [ "$status" -eq 0 ] || { echo "$stderr" >&2; return 1; }
    [ -z "$output" ] || { printf '%s\n' "$output" >&2; return 1; }
}

@test "lamboot-diagnose has no gap in its help architecture" { audit lamboot-diagnose; }
@test "lamboot-doctor has no gap in its help architecture" { audit lamboot-doctor; }
@test "lamboot-toolkit has no gap in its help architecture, for its own subcommands or the suite's tools" {
    lbt_unless_repacked vendor/bin
    audit lamboot-toolkit;
}

@test "the toolkit takes help for each of its own subcommands, the one that is also a tool's name included" {
    local w
    for w in list status run doctor explain update verify version help; do
        run --separate-stderr "$REPO/tools/lamboot-toolkit" help "$w"
        [ "$status" -eq 0 ] || { echo "help $w: exit $status" >&2; return 1; }
        [[ "$output" == *"lamboot-toolkit $w"* ]] || { echo "help $w: no page" >&2; return 1; }
    done
    run --separate-stderr "$REPO/tools/lamboot-toolkit" help doctor
    [[ "$output" == *"subcommand reference"* ]]
}

@test "help for a tool that has no help of its own is built from its registry, and a bad subcommand is a usage error" {
    run --separate-stderr "$REPO/tools/lamboot-toolkit" help nvram clean
    [ "$status" -eq 0 ]
    [[ "$output" == *"SYNTAX:"* ]]
    run --separate-stderr "$REPO/tools/lamboot-toolkit" help nvram nonesuch
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"no subcommand 'nonesuch'"* ]]
    run --separate-stderr "$REPO/tools/lamboot-toolkit" help nonesuch
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown tool: nonesuch"* ]]
}

@test "the bundled programs and a tool with no registry are reached through help" {
    lbt_unless_repacked vendor/bin
    local t
    for t in capcheck reader pve-monitor inspect; do
        run --separate-stderr "$REPO/tools/lamboot-toolkit" help "$t"
        [ "$status" -eq 0 ] || { echo "help $t: exit $status" >&2; return 1; }
        [ -n "$output" ]
    done
}

@test "list --json gives each tool's maturity as its registry's first entry says" {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    run --separate-stderr "$REPO/tools/lamboot-toolkit" list --json
    [ "$status" -eq 0 ]
    local t want got
    for t in lamboot-diagnose lamboot-doctor lamboot-toolkit; do
        want=$("$REPO/tools/$t" --dump-registry | jq -r '.subcommands[0].maturity')
        got=$(printf '%s' "$output" | jq -r --arg t "$t" '.data.tools[] | select(.name == $t) | .maturity')
        [ "$got" = "$want" ] || { echo "$t: list says $got, registry says $want" >&2; return 1; }
    done
}
