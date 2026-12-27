#!/usr/bin/env bats
# Every command lamboot-backup suggests exists: the three suggested commands of
# the lab's findings pages named subcommands and flags that weren't there, so
# this checks each against the tools' own registries. Three sources: the
# commands in the id catalog, the registry's examples, and the remediation a
# real run puts in its --json output.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    backup_require_jq
    CHECK="$BK_HARNESS/check-commands.py"
    TOOLS="$BK_REPO/tools"
    LAB_SNAP="$BK_LAB/snapshot-0.9.2-s.json"
}

@test "the checker itself finds a missing subcommand and a missing flag" {
    run python3 "$CHECK" "$TOOLS" <<< "sudo lamboot-esp recreate"
    [ "$status" -eq 1 ]
    run python3 "$CHECK" "$TOOLS" <<< "sudo lamboot-repair --no-such-repair-flag"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--no-such-repair-flag"* ]]
    run python3 "$CHECK" "$TOOLS" <<< "lamboot-backup restore x --no-such-flag"
    [ "$status" -eq 1 ]
}

@test "every command the catalog gives for a lamboot-backup or lamboot-nvram finding exists" {
    jq -r '.ids[] | select(.tool == "lamboot-backup" or .tool == "lamboot-nvram") | .remediation.commands[]?' "$BK_REPO/docs/findings/catalog.json" > "$BATS_TEST_TMPDIR/cmds"
    [ -s "$BATS_TEST_TMPDIR/cmds" ]
    run python3 "$CHECK" "$TOOLS" < "$BATS_TEST_TMPDIR/cmds"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every example in the lamboot-backup and lamboot-nvram registries is a command that exists" {
    local t
    for t in lamboot-backup lamboot-nvram; do
        LAMBOOT_LIB_DIR="$BK_REPO/lib" "$TOOLS/$t" --dump-registry | jq -r '.subcommands[].examples[]?' >> "$BATS_TEST_TMPDIR/examples"
    done
    [ -s "$BATS_TEST_TMPDIR/examples" ]
    run python3 "$CHECK" "$TOOLS" < "$BATS_TEST_TMPDIR/examples"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "the remediation a real restore dry run prints names only commands that exist" {
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    backup_run_closed restore "$LAB_SNAP" --dry-run --json
    printf '%s' "$output" | jq -r '.findings[].remediation | select(. != null) | (.command // empty), ((.action // [])
        | if type == "array" then join(" ") else empty end)' | grep -v '^$' > "$BATS_TEST_TMPDIR/real" || true
    [ -s "$BATS_TEST_TMPDIR/real" ]
    run python3 "$CHECK" "$TOOLS" < "$BATS_TEST_TMPDIR/real"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}
