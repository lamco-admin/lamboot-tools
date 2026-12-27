#!/usr/bin/env bats
# The man pages of the Proxmox tools and lamboot-inspect: what the generator
# writes from their registries has the sections SPEC-LAMBOOT-TOOLKIT-V1 section
# 10 lists where the registry has the data (OPTIONS and EXAMPLES included),
# names no flag the tool rejects, and renders without a warning.

load support/helpers
load support/dev-only

PAGES=(lamboot-pve-setup lamboot-pve-fleet lamboot-pve-migrate lamboot-pve-monitor lamboot-pve-ovmf-vars lamboot-inspect)

setup() {
    lbt_isolate_env
}

tool_path() {
    case "$1" in
        lamboot-inspect) echo "$LBT_REPO/tools/lamboot-inspect" ;;
        *) echo "$LBT_REPO/pve/tools/$1" ;;
    esac
}

@test "each page has NAME, SYNOPSIS, DESCRIPTION, SUBCOMMANDS, OPTIONS, EXIT STATUS, EXAMPLES and SEE ALSO" {
    lbt_unless_repacked man/lamboot-inspect.1
    local t s
    for t in "${PAGES[@]}"; do
        for s in NAME SYNOPSIS DESCRIPTION SUBCOMMANDS OPTIONS "EXIT STATUS" EXAMPLES "SEE ALSO"; do
            grep -q "^\.SH $s\$" "$LBT_REPO/man/$t.1" || { echo "$t.1 lacks $s" >&2; false; }
        done
    done
}

@test "each page's OPTIONS lists the flags its registry documents" {
    lbt_unless_repacked man/lamboot-inspect.1
    local t flag
    for t in "${PAGES[@]}"; do
        run bash -c 'LAMBOOT_LIB_DIR="$1/lib" "$2" --dump-registry | python3 -I -c "
import json, sys
d = json.load(sys.stdin)
seen = []
for s in d[\"subcommands\"]:
    for a in s[\"args\"]:
        n = a[\"name\"].split()[0]
        if n.startswith(\"-\") and n not in seen:
            seen.append(n)
print(\"\\n\".join(seen))"' _ "$LBT_REPO" "$(tool_path "$t")"
        [ "$status" -eq 0 ]
        for flag in $output; do
            grep -qF -- "${flag//-/\\-}" "$LBT_REPO/man/$t.1" || { echo "$t.1 doesn't show $flag" >&2; false; }
        done
    done
}

@test "the pages render without a warning" {
    lbt_unless_repacked man/lamboot-inspect.1
    command -v groff >/dev/null || skip "groff not installed"
    local t
    for t in "${PAGES[@]}"; do
        run groff -k -man -ww -z "$LBT_REPO/man/$t.1"
        # The .\" comment line is the generator's; a warning that names it is its own.
        [ -z "$(printf '%s\n' "$output" | grep -v 'cannot adjust line\|cannot break line' || true)" ] || { echo "$t.1: $output" >&2; false; }
    done
}

@test "the monitor, the OVMF builder and lamboot-inspect list only flags they take" {
    ! grep -q '\\-\\-dry\\-run' "$LBT_REPO/man/lamboot-pve-monitor.1"
    ! grep -q '\\-\\-offline' "$LBT_REPO/man/lamboot-pve-monitor.1"
    ! grep -q '\\-\\-yes' "$LBT_REPO/man/lamboot-pve-ovmf-vars.1"
    ! grep -q '\\-\\-auto' "$LBT_REPO/man/lamboot-inspect.1"
}

@test "a registry that says root is needed only sometimes says so on the page" {
    lbt_unless_repacked man/lamboot-inspect.1
    grep -q 'Requires root only when the ESP is mounted' "$LBT_REPO/man/lamboot-inspect.1"
}

@test "every pve and inspect page equals a fresh generation" {
    lbt_unless_repacked man/lamboot-inspect.1
    local t
    for t in "${PAGES[@]}"; do
        SOURCE_DATE_EPOCH=0 LAMBOOT_LIB_DIR="$LBT_REPO/lib" "$LBT_REPO/scripts/registry-to-man" "$(tool_path "$t")" "$BATS_TEST_TMPDIR/man" >/dev/null
        diff <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$BATS_TEST_TMPDIR/man/$t.1") \
             <(sed -E 's/^(\.TH "[^"]*" "[^"]*") "[0-9-]+"/\1 "-"/' "$LBT_REPO/man/$t.1") || { echo "$t.1 is stale: run make man" >&2; false; }
    done
}
