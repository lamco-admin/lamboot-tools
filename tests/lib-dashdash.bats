#!/usr/bin/env bats
# A bare "--" ends option parsing in every tool. The library part is rc 6 from
# parse_common_flag (and the shared loop); each tool's own parser adds one case.
# Tools that have not yet are listed in support/dashdash-pending.txt with their
# owner; the list entry must be removed when the tool is fixed.

load support/helpers

PENDING="$BATS_TEST_DIRNAME/support/dashdash-pending.txt"

setup() {
    lbt_isolate_env
    lbt_load_lib
}

@test "parse_common_flag returns 6 for a bare --" {
    run parse_common_flag --
    [ "$status" -eq 6 ]
}

@test "parse_common_flag still returns 0 for an option it does not know" {
    run parse_common_flag --nope
    [ "$status" -eq 0 ]
}

@test "a tool loop on parse_common_flag can stop at -- and keep the rest" {
    run bash -c '
        source "$1"
        args=(--json -- --json --esp x)
        rest=()
        i=0
        while (( i < ${#args[@]} )); do
            parse_common_flag "${args[i]}"; rc=$?
            if [[ $rc -eq 6 ]]; then rest=("${args[@]:i+1}"); break; fi
            i=$((i+1))
        done
        printf "%s|" "${rest[@]}"' _ "$LBT_LIB"
    [ "$output" = "--json|--esp|x|" ]
}

check_dashdash() {
    local tool="$1"; shift
    local path="$LBT_REPO/$tool" out rc=0
    [ -x "$path" ] || skip "$tool not present"
    cd "$BATS_TEST_TMPDIR"
    out=$(LAMBOOT_LIB_DIR="$LBT_REPO/lib" timeout 10 "$path" "$@" --dry-run -- 2>&1 </dev/null) || rc=$?
    local bad=0
    [[ "$out" == *"unknown option: --"* || "$out" == *"unknown subcommand: --"* || "$out" == *"unknown argument: --"* ]] && bad=1
    if grep -q "^${tool##*/}[[:space:]]" "$PENDING"; then
        if [ "$bad" -eq 0 ]; then
            echo "$tool accepts a bare --: remove it from dashdash-pending.txt" >&2
            return 1
        fi
        skip "call site pending ($(grep "^${tool##*/}[[:space:]]" "$PENDING" | cut -f2))"
    fi
    [ "$bad" -eq 0 ]
}

@test "tool lamboot-diagnose: a bare -- is not an unknown option" { check_dashdash tools/lamboot-diagnose; }
@test "tool lamboot-doctor: a bare -- is not an unknown option" { check_dashdash tools/lamboot-doctor; }
@test "tool lamboot-toolkit: a bare -- is not an unknown option" { check_dashdash tools/lamboot-toolkit; }
@test "tool lamboot-esp: a bare -- is not an unknown option" { check_dashdash tools/lamboot-esp; }
@test "tool lamboot-repair: a bare -- is not an unknown option" { check_dashdash tools/lamboot-repair; }
@test "tool lamboot-migrate: a bare -- is not an unknown option" { check_dashdash tools/lamboot-migrate; }
@test "tool lamboot-signing-keys: a bare -- is not an unknown option" { check_dashdash tools/lamboot-signing-keys; }
@test "tool lamboot-uki-build: a bare -- is not an unknown option" { check_dashdash tools/lamboot-uki-build; }
@test "tool lamboot-backup: a bare -- is not an unknown option" { check_dashdash tools/lamboot-backup; }
@test "tool lamboot-pve-setup: a bare -- is not an unknown option" { check_dashdash pve/tools/lamboot-pve-setup; }
@test "tool lamboot-pve-fleet: a bare -- is not an unknown option" { check_dashdash pve/tools/lamboot-pve-fleet; }
@test "tool lamboot-pve-migrate: a bare -- is not an unknown option" { check_dashdash pve/tools/lamboot-pve-migrate; }
