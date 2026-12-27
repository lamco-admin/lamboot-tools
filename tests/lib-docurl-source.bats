#!/usr/bin/env bats
# One constant decides where every finding's documentation URL points, and the
# retired domain does not appear anywhere.

load support/helpers

PENDING="$BATS_TEST_DIRNAME/support/docurl-literal-pending.txt"
EMBED="$BATS_TEST_DIRNAME/support/embed-schema.py"

setup() {
    lbt_isolate_env
}

# The retired name, built here so this file does not contain it.
OLD_DOMAIN="lamboot""."dev

@test "the retired domain appears nowhere outside the two files that say it never existed" {
    cd "$LBT_REPO"
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        run git grep -n -i -F "$OLD_DOMAIN" -- . ':!CHANGELOG.md' ':!docs/CROSS-REPO-STATUS.md' ':!docs/archive' ':!docs/analysis'
    else
        run grep -rnI -i -F --exclude=CHANGELOG.md --exclude=CROSS-REPO-STATUS.md --exclude-dir=build "$OLD_DOMAIN" .
    fi
    [ "$status" -eq 1 ]
}

@test "the CROSS-REPO-STATUS and CHANGELOG lines that mention it only say it never existed" {
    cd "$LBT_REPO"
    run grep -Hn -s -i -F "$OLD_DOMAIN" CHANGELOG.md docs/CROSS-REPO-STATUS.md
    while IFS= read -r l; do
        [ -n "$l" ] || continue
        [[ "$l" == *"never existed"* || "$l" == *"not a thing"* || "$l" == *"was never"* ]] || { echo "live mention: $l" >&2; return 1; }
    done <<< "$output"
}

@test "changing the one constant line changes every URL the library builds" {
    local copy="$BATS_TEST_TMPDIR/lib2.sh"
    sed 's|LAMBOOT_DOC_BASE="[^"]*"|LAMBOOT_DOC_BASE="https://docs.example.test/f"|g' < "$LBT_LIB" > "$copy"
    [ "$(diff "$LBT_LIB" "$copy" | grep -c '^<')" -eq 1 ]
    run bash -c '
        source "$1"
        LAMBOOT_STRICT_JSON=1
        LAMBOOT_REMEDIATION_LEVEL=2
        r=$(remediation_json a.b S C)
        r2=$(remediation_json_argv a.b S safe t)
        emit_finding a.c cat info pass T M "{}" "{}"
        printf "%s\n%s\n%s\n%s\n" "$(finding_doc_url a.b)" "$r" "$r2" "$(print_findings_human)"' _ "$copy"
    [[ "${lines[0]}" == "https://docs.example.test/f/a.b/" ]]
    [[ "${lines[1]}" == *'"doc_url":"https://docs.example.test/f/a.b/"'* ]]
    [[ "${lines[2]}" == *'"doc_url":"https://docs.example.test/f/a.b/"'* ]]
    [[ "$output" == *"Docs: https://docs.example.test/f/a.c/"* ]]
    [[ "$output" != *"github.com/lamco-admin/lamboot-tools"* ]]
}

@test "the generator carries a new constant into the Python envelope, and --check notices a stale copy" {
    local tree="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$tree/lib" "$tree/tools/lamboot_toolkit"
    cp "$LBT_REPO/lib/lamboot-toolkit-lib.sh" "$LBT_REPO/lib/lamboot-envelope.schema.json" "$tree/lib/"
    cp "$LBT_REPO/tools/lamboot_toolkit/envelope.py" "$tree/tools/lamboot_toolkit/"
    run python3 "$EMBED" --check --root "$tree"
    [ "$status" -eq 0 ]
    sed -i 's|LAMBOOT_DOC_BASE="[^"]*"|LAMBOOT_DOC_BASE="https://docs.example.test/f"|g' "$tree/lib/lamboot-toolkit-lib.sh"
    run python3 "$EMBED" --check --root "$tree"
    [ "$status" -ne 0 ]
    python3 "$EMBED" --root "$tree"
    run python3 "$EMBED" --check --root "$tree"
    [ "$status" -eq 0 ]
    run python3 -c '
import sys
sys.path.insert(0, sys.argv[1] + "/tools")
from lamboot_toolkit import envelope
print(envelope.finding_doc_url("a.b"))' "$tree"
    [ "$output" = "https://docs.example.test/f/a.b/" ]
}

@test "the generated copies in the repository are current" {
    run python3 "$EMBED" --check
    [ "$status" -eq 0 ]
}

# Tools that still carry their own base or a literal finding URL; each owner
# deletes it when the tool calls remediation_json. A listed file with none
# left must leave the list, so the list can't go stale.
@test "no tool builds a finding URL outside the library (pending list)" {
    cd "$LBT_REPO"
    local f n bad=0 name
    for f in tools/* pve/tools/* lib/lamboot-capcheck-bridge.sh; do
        [ -f "$f" ] || continue
        name="${f##*/}"
        n=$(grep -cE '^\s*(readonly )?DOC_BASE=|doc_url\\?"?: ?\\?"https?://|"doc_url":"https?://' "$f" || true)
        if grep -q "^${name}[[:space:]]" "$PENDING"; then
            if [ "$n" -eq 0 ]; then echo "$f has no own URL left: remove it from docurl-literal-pending.txt" >&2; bad=1; fi
        elif [ "$n" -gt 0 ]; then
            echo "$f builds its own finding URL ($n places)" >&2; bad=1
        fi
    done
    [ "$bad" -eq 0 ]
}

# The address of a finding page is built in the library and, for the Python
# tools, in envelope.py (a copy a test proves equal). Nothing else prints one.
@test "no tool, library file or registry string carries the findings base address or a repository path to a finding page" {
    cd "$LBT_REPO"
    run grep -rnI -E --exclude-dir=tests --exclude-dir=__pycache__ --exclude=lamboot-toolkit-lib.sh --exclude=envelope.py 'lamco\.ai/products/lamboot-tools/findings|blob/[A-Za-z0-9_.-]+/docs/findings' tools pve lib man
    [ "$status" -eq 1 ] || { echo "$output" >&2; return 1; }
}

@test "no bash tool or library file builds a finding address by hand: the bridge leaves it to finding_doc_url" {
    cd "$LBT_REPO"
    run grep -rnI -E --exclude-dir=tests --exclude-dir=__pycache__ --exclude=lamboot-toolkit-lib.sh --exclude=envelope.py 'doc_base|LAMBOOT_DOC_BASE' tools pve lib
    [ "$status" -eq 1 ] || { echo "$output" >&2; return 1; }
}

@test "the Python envelope's constant and function agree with the library for every catalog id" {
    lbt_require_jq
    export LAMBOOT_LIB_DIR="$LBT_REPO/lib"
    lbt_load_lib
    local ids="$BATS_TEST_TMPDIR/ids" want="$BATS_TEST_TMPDIR/want" have="$BATS_TEST_TMPDIR/have" id
    { jq -r '.ids[].id, .families[].id, (.families[].instances[]?)' "$LBT_REPO/docs/findings/catalog.json"
      printf '%s\n' fleet.vm.101.integration bls.6.12.0-1.fc45.x86_64.valid nvram.a-new-category ukibuild.inspect.section.linux capcheck.domain.x.y.z zzz.nothing; } > "$ids"
    while IFS= read -r id; do finding_doc_url "$id"; printf '\n'; done < "$ids" > "$want"
    python3 -I -c '
import sys
sys.path.insert(0, sys.argv[1] + "/tools")
from lamboot_toolkit import envelope
for line in open(sys.argv[2], encoding="utf-8").read().splitlines():
    print(envelope.finding_doc_url(line))' "$LBT_REPO" "$ids" > "$have"
    diff "$want" "$have"
}
