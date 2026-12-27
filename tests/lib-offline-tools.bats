#!/usr/bin/env bats
# A tool honors --offline where its registry says an offline form exists and
# refuses with exit 6 where it doesn't; it never accepts the flag and ignores
# it. Subcommands that don't yet are in support/offline-pending.txt with their
# owner, and a fixed one must leave the list.

load support/helpers
load support/offline

PENDING="$BATS_TEST_DIRNAME/support/offline-pending.txt"

setup() {
    lbt_isolate_env
    lbt_require_jq
}

check_offline() {
    local tool="$1" sub oc root rc bad=0 ok line out
    [ -x "$LBT_REPO/$tool" ] || skip "$tool not present"
    out=$(lbt_offline_probe "$tool")
    [ -n "$out" ] || { echo "$tool: empty registry" >&2; return 1; }
    while IFS=$'\t' read -r sub oc root rc; do
        ok=0
        if [ "$oc" = "false" ]; then
            if [ "$rc" -eq 6 ]; then ok=1; fi
            if [ "$rc" -eq 7 ] && [ "$root" = "true" ]; then ok=1; fi
        else
            if [ "$rc" -ne 0 ]; then ok=1; fi
        fi
        line="${tool##*/}"$'\t'"$sub"$'\t'
        if grep -qF -- "$line" "$PENDING"; then
            if [ "$ok" -eq 1 ]; then echo "$tool $sub now behaves: remove it from offline-pending.txt" >&2; bad=1; fi
        elif [ "$ok" -eq 0 ]; then
            echo "$tool $sub (offline-capable=$oc) exited $rc with --offline /nonexistent" >&2; bad=1
        fi
    done <<< "$out"
    [ "$bad" -eq 0 ]
}

@test "the probe reports a subcommand's registry flags and exit code" {
    run lbt_offline_probe tools/lamboot-esp
    [[ "$output" == *$'check\ttrue\t'* ]]
}

@test "tool lamboot-diagnose: --offline is honored or refused with 6" { check_offline tools/lamboot-diagnose; }
@test "tool lamboot-doctor: --offline is honored or refused with 6" { check_offline tools/lamboot-doctor; }
@test "tool lamboot-esp: --offline is honored or refused with 6" { check_offline tools/lamboot-esp; }
@test "tool lamboot-migrate: --offline is honored or refused with 6" { check_offline tools/lamboot-migrate; }
@test "tool lamboot-repair: --offline is honored or refused with 6" { check_offline tools/lamboot-repair; }
@test "tool lamboot-signing-keys: --offline is honored or refused with 6" { check_offline tools/lamboot-signing-keys; }
@test "tool lamboot-uki-build: --offline is honored or refused with 6" { check_offline tools/lamboot-uki-build; }
@test "tool lamboot-backup: --offline is honored or refused with 6" { check_offline tools/lamboot-backup; }
@test "tool lamboot-pve-setup: --offline is honored or refused with 6" { check_offline pve/tools/lamboot-pve-setup; }
@test "tool lamboot-pve-fleet: --offline is honored or refused with 6" { check_offline pve/tools/lamboot-pve-fleet; }
@test "tool lamboot-pve-migrate: --offline is honored or refused with 6" { check_offline pve/tools/lamboot-pve-migrate; }
