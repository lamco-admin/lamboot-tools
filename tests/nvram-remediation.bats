#!/usr/bin/env bats
# Every command lamboot-nvram suggests exists. The remediation of a hygiene
# finding is built from its category, so this runs the clean preview on the
# lab's output and checks each suggested command against the tools' registries
# with the same checker the backup test uses.

load support/helpers

setup() {
    NVRAM="$BATS_TEST_DIRNAME/../tools/lamboot-nvram"
    FIXDIR="$BATS_TEST_DIRNAME/fixtures/small/nvram-clone384"
    CHECK="$BATS_TEST_DIRNAME/fixtures/small/backup-harness/check-commands.py"
    lbt_isolate_env
    lbt_need jq
    lbt_stub efibootmgr 'cat "$FIXDIR/efibootmgr-v-clone384.txt"'
    lbt_stub lsblk 'printf "%s\n" d6c9cd10-8cc7-4904-a071-ad94798cb9ad'
    export FIXDIR
}

@test "the commands a clean preview suggests exist" {
    run "$NVRAM" clean --json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -r '.findings[].remediation | select(. != null) | (.command // empty)' | grep -v '^$' > "$BATS_TEST_TMPDIR/cmds" || true
    [ -s "$BATS_TEST_TMPDIR/cmds" ]
    run python3 "$CHECK" "$BATS_TEST_DIRNAME/../tools" < "$BATS_TEST_TMPDIR/cmds"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "a suggested command for every hygiene category exists" {
    local c
    for c in dangling duplicate dead-os orphan-bootorder; do
        printf 'sudo lamboot-nvram clean --category %s --apply\n' "$c"
    done > "$BATS_TEST_TMPDIR/cmds"
    run python3 "$CHECK" "$BATS_TEST_DIRNAME/../tools" < "$BATS_TEST_TMPDIR/cmds"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}
