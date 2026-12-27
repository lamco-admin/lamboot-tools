#!/usr/bin/env bats
# Every finding id lamboot-signing-keys and lamboot-uki-build emit has a page in
# docs/findings/, no page of theirs is marked "Needs review", and the pages
# that this branch corrected say what the code does now.

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

emitted_ids() {   # emitted_ids TOOL: every literal finding id passed to emit_finding
    grep -oE 'emit_finding "[A-Za-z0-9_.$]+"' "$REPO/tools/$1" | sed -E 's/emit_finding "(.*)"/\1/' | sort -u
}

load support/dev-only

@test "every finding id the two tools emit has a page, or belongs to a family that has one" {
    local tool id missing=""
    for tool in lamboot-signing-keys lamboot-uki-build; do
        for id in $(emitted_ids "$tool"); do
            [[ "$id" == *'$'* ]] && continue
            [ -f "$REPO/docs/findings/$id.md" ] || missing+=" $id"
        done
    done
    echo "no page for:$missing"
    [ -z "$missing" ]
}

@test "the ids built from a variable are covered by a family page" {
    grep -q 'keys.status.var_\$name' "$REPO/tools/lamboot-signing-keys"
    [ -f "$REPO/docs/findings/keys.status.var_NAME.md" ]
    [ -f "$REPO/docs/findings/ukibuild.inspect.sectionNAME.md" ]
}

@test "no page of either tool is marked Needs review" {
    local f hits=""
    for f in "$REPO"/docs/findings/keys.*.md "$REPO"/docs/findings/ukibuild.*.md; do
        grep -q 'Needs review' "$f" && hits+=" $(basename "$f")"
    done
    echo "marked:$hits"
    [ -z "$hits" ]
}

@test "the corrected pages say what the code does: --force moves files aside, the tool's mode isn't a firmware mode" {
    grep -q 'moves each existing file aside' "$REPO/docs/findings/keys.exists.refused.md"
    run grep -q -- '--force. replaces existing files' "$REPO/docs/findings/keys.exists.refused.md"
    [ "$status" -ne 0 ]
    grep -q 'own mode for this run' "$REPO/docs/findings/keys.status.mode.md"
    grep -q 'lamboot-signing-keys backup' "$REPO/docs/findings/keys.hierarchy.complete.md"
    run grep -l 'KEY-GENERATION' "$REPO"/docs/findings/keys.hierarchy.complete.md "$REPO"/docs/findings/keys.exists.refused.md
    [ "$status" -ne 0 ]
}

@test "every page's fix commands use only options the tool's registry has" {
    lbt_dev_only docs/findings/_source
    run python3 "$REPO/scripts/gen-findings-index.py" --root "$REPO" --check all
    echo "$output"
    [ "$status" -eq 0 ]
}
