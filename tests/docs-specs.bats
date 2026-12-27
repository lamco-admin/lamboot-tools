#!/usr/bin/env bats
# The per-tool specs are live contracts. Each carries a status line and an
# "Implemented and not yet" table, and the table equals the one that
# `scripts/verify-claims.sh --gaps` prints from the tool's registry. When a
# tool gains or loses a documented flag, this test fails until the table is
# regenerated.

load support/docs-files

setup() { lbt_dev_only docs/SPEC-LAMBOOT-TOOLKIT-V1.md; }

TOOL_SPECS=(
    docs/SPEC-LAMBOOT-DIAGNOSE.md
    docs/SPEC-LAMBOOT-DOCTOR.md
    docs/SPEC-LAMBOOT-ESP.md
    docs/SPEC-LAMBOOT-REPAIR.md
    docs/SPEC-LAMBOOT-SIGNING-KEYS.md
    docs/SPEC-LAMBOOT-UKI-BUILD.md
    docs/SPEC-LAMBOOT-BACKUP.md
)

@test "each per-tool spec's table equals the generated gap table" {
    run docs_lint specs "${TOOL_SPECS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "each per-tool spec says it is a live contract and has the table section" {
    for f in "${TOOL_SPECS[@]}"; do
        grep -q '^\*\*Status:\*\* Live contract' "$DOCS_REPO/$f" || { echo "$f: no live-contract status line"; return 1; }
        grep -q '^## Implemented and not yet$' "$DOCS_REPO/$f" || { echo "$f: no table section"; return 1; }
    done
}

@test "the suite spec and the draft design spec carry a status line" {
    grep -q '^\*\*Status:\*\* Live contract' "$DOCS_REPO/docs/SPEC-LAMBOOT-TOOLKIT-V1.md"
    grep -q '^\*\*Implementation:\*\* partly built' "$DOCS_REPO/docs/SPEC-LAMBOOT-BOOT-AUDIT-AND-HYGIENE.md"
}

@test "the checker notices a table that no longer matches the registry" {
    python3 -c 'import sys; sys.stdout.write(sys.stdin.read().replace("| `--esp` | flag | implemented |", "| `--esp` | flag | not yet |"))' < "$DOCS_REPO/docs/SPEC-LAMBOOT-ESP.md" > "$BATS_TEST_TMPDIR/SPEC-LAMBOOT-ESP.md"
    run docs_lint specs "$BATS_TEST_TMPDIR/SPEC-LAMBOOT-ESP.md"
    [ "$status" -eq 1 ]
    [[ "$output" == *"differs"* ]]
}
