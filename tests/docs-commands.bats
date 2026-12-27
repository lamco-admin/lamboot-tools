#!/usr/bin/env bats
# Every command line shown in the documents is one the tools accept today.
# A fenced line, or an inline `code` span, that starts with a lamboot tool
# name must name a real tool, a subcommand and options its registry knows.
# A line that says "planned for", "not yet" or "not lab-verified" is skipped:
# that is how a document shows something staged for a later release.

load support/docs-files

@test "the commands in the reader documents parse against the registries" {
    run docs_lint commands "${USER_DOCS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the commands in the live dev documents parse against the registries" {
    lbt_dev_only docs/RELEASE.md
    run docs_lint commands docs/PROXMOX-INTEGRATION-ROADMAP.md docs/RELEASE.md docs/PACKAGING.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the checker rejects a tool, a subcommand and an option that don't exist" {
    printf '%s\n' '```bash' 'lamboot-nosuch run' 'sudo lamboot-backup frobnicate' 'lamboot-esp check --no-such-flag' 'lamboot-esp check --json' '```' > "$BATS_TEST_TMPDIR/bad.md"
    run docs_lint commands "$BATS_TEST_TMPDIR/bad.md"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no such tool: lamboot-nosuch"* ]]
    [[ "$output" == *"has no subcommand 'frobnicate'"* ]]
    [[ "$output" == *"has no option --no-such-flag"* ]]
    [ "$(printf '%s\n' "$output" | wc -l)" -eq 3 ]
}

@test "a line marked as planned is skipped" {
    printf '%s\n' '```bash' 'lamboot-esp resize 512    # planned for 0.11.0' '```' > "$BATS_TEST_TMPDIR/planned.md"
    run docs_lint commands "$BATS_TEST_TMPDIR/planned.md"
    [ "$status" -eq 0 ]
}
