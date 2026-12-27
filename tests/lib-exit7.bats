#!/usr/bin/env bats
# A mutating subcommand refuses a non-root caller with exit 7 before it writes
# anything (SPEC-TOOLKIT-V1 4.5). The subcommands come from each tool's
# registry (requires_root). Subcommands that do not refuse yet are in
# support/exit7-pending.txt with their owner; a fixed one must leave the list.

load support/helpers
load support/exit7

PENDING="$BATS_TEST_DIRNAME/support/exit7-pending.txt"

setup() {
    lbt_isolate_env
    lbt_require_jq
    [ "$EUID" -ne 0 ] || skip "root is never refused"
}

check_refusals() {
    local tool="$1" sub rc n bad=0 line
    [ -x "$LBT_REPO/$tool" ] || skip "$tool not present"
    local out
    out=$(lbt_root_refusals "$tool")
    [ -n "$out" ] || { echo "$tool: no root subcommand found in the registry" >&2; return 1; }
    while IFS=$'\t' read -r sub rc n; do
        line="${tool##*/}"$'\t'"$sub"
        if grep -qF -- "$line" "$PENDING"; then
            if [ "$rc" -eq 7 ] && [ "$n" -eq 0 ]; then
                echo "$tool $sub now refuses with 7: remove it from exit7-pending.txt" >&2; bad=1
            fi
            continue
        fi
        if [ "$rc" -ne 7 ]; then echo "$tool $sub exited $rc, want 7" >&2; bad=1; fi
        if [ "$n" -ne 0 ]; then echo "$tool $sub wrote $n file(s) before refusing" >&2; bad=1; fi
    done <<< "$out"
    [ "$bad" -eq 0 ]
}

@test "the helper reports the subcommands the registry marks requires_root" {
    run lbt_root_refusals tools/lamboot-esp
    [[ "$output" == *$'clean\t'* ]]
    [[ "$output" == *$'deploy\t'* ]]
}

@test "the helper catches a tool that writes before it checks root" {
    mkdir -p "$BATS_TEST_TMPDIR/fake/tools" "$BATS_TEST_TMPDIR/fake/lib"
    cp "$LBT_REPO"/lib/*.sh "$BATS_TEST_TMPDIR/fake/lib/"
    cat > "$BATS_TEST_TMPDIR/fake/tools/lamboot-fake" <<'TOOL'
#!/bin/bash
[[ "$1" == "--dump-registry" ]] && { printf '{"subcommands":[{"name":"go","requires_root":true}]}\n'; exit 0; }
: > "$PWD/leftover"
exit 0
TOOL
    chmod +x "$BATS_TEST_TMPDIR/fake/tools/lamboot-fake"
    LBT_REPO="$BATS_TEST_TMPDIR/fake"
    run lbt_root_refusals tools/lamboot-fake
    [ "$output" = $'go\t0\t1' ]
}

@test "tool lamboot-doctor: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-doctor; }
@test "tool lamboot-esp: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-esp; }
@test "tool lamboot-migrate: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-migrate; }
@test "tool lamboot-repair: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-repair; }
@test "tool lamboot-signing-keys: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-signing-keys; }
@test "tool lamboot-backup: root subcommands refuse a non-root caller with 7" { check_refusals tools/lamboot-backup; }
@test "tool lamboot-pve-setup: root subcommands refuse a non-root caller with 7" { check_refusals pve/tools/lamboot-pve-setup; }
@test "tool lamboot-pve-fleet: root subcommands refuse a non-root caller with 7" { check_refusals pve/tools/lamboot-pve-fleet; }
@test "tool lamboot-pve-migrate: root subcommands refuse a non-root caller with 7" { check_refusals pve/tools/lamboot-pve-migrate; }
