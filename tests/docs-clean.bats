#!/usr/bin/env bats
# What a document must not contain: the old domain name, a private path, an
# internal id, a lab VM number, an AI attribution, an em or en dash in prose.
# The public sync's strict scan stops on the private-path patterns, and it
# ships no docs/ files, so a shipped file must not name one either.

load support/docs-files

@test "reader documents hold no old domain, private path, internal id, lab VM or private repository name" {
    run docs_lint banned "${USER_DOCS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the hand-written man pages pass the same strict patterns" {
    run docs_lint banned "${HAND_MAN[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the finding pages the site renders name no private path, internal id or lab VM" {
    run docs_lint banned-light "$DOCS_REPO"/docs/findings/*.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the website correction sheets pass the strict patterns, hold no dash in prose and no attribution" {
    lbt_dev_only docs/handoff
    run docs_lint banned "${SHEETS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
    run docs_lint dashes "${SHEETS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
    run docs_lint attribution "${SHEETS[@]}"
    [ "$status" -eq 0 ]
}

@test "every correction names a live page address and the manifest's files exist" {
    lbt_dev_only docs/handoff
    for f in "$DOCS_REPO"/docs/handoff/website/corrections/*.md; do
        grep -q '^\*\*Page:\*\* <https://lamco.ai/products/lamboot' "$f" || { echo "no page address: $f"; return 1; }
    done
    while IFS=$'\t' read -r name cmd; do
        [ -f "$DOCS_REPO/docs/handoff/samples/$name.txt" ] || { echo "no sample $name"; return 1; }
        [ -n "$cmd" ] || { echo "no command for $name"; return 1; }
    done < "$DOCS_REPO/docs/handoff/website/sample-commands.tsv"
    for f in MANIFEST.md ADDRESSES.md render-tool-page.py tool-page-lamboot-backup.md; do
        [ -f "$DOCS_REPO/docs/handoff/website/$f" ] || { echo "missing $f"; return 1; }
    done
}

@test "every lamco.ai address in the manifest and the tool page is in the addresses table" {
    lbt_dev_only docs/handoff
    run bash -c 'cd "$1/docs/handoff/website" && grep -ohE "https://lamco.ai[^ )>\`]*" MANIFEST.md tool-page-lamboot-backup.md pages/*.md | sort -u' _ "$DOCS_REPO"
    for a in $output; do
        a=${a%.}
        grep -qF "$a" "$DOCS_REPO/docs/handoff/website/ADDRESSES.md" || { echo "not in ADDRESSES.md: $a"; return 1; }
    done
}

@test "the tool page equals a fresh render of the registry" {
    lbt_dev_only docs/handoff
    run python3 "$DOCS_REPO/docs/handoff/website/render-tool-page.py" "$DOCS_REPO/docs/handoff/registry/lamboot-backup.json"
    [ "$status" -eq 0 ]
    [ "$output" = "$(cat "$DOCS_REPO/docs/handoff/website/tool-page-lamboot-backup.md")" ]
}

@test "dev documents and specs hold no old domain, internal id or lab VM number" {
    lbt_dev_only docs/SPEC-LAMBOOT-TOOLKIT-V1.md
    run docs_lint banned-light "${DEV_DOCS[@]}" "${SPECS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "no document carries an AI attribution" {
    run docs_lint attribution "${USER_DOCS[@]}" "${DEV_DOCS[@]}" "${SPECS[@]}" "${HAND_MAN[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "reader documents use no em or en dash in prose" {
    run docs_lint dashes "${USER_DOCS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the README names no docs/ file, because the public tree ships none" {
    run docs_lint docs-refs README.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the checker flags a home path, the old domain and an internal id" {
    dom="lamboot.""dev"
    printf '%s\n' 'See ~/'"lamboot-"'dev/x.' "Visit $dom now." 'Finding T1-04 is open.' 'A clean line.' > "$BATS_TEST_TMPDIR/b.md"
    run docs_lint banned "$BATS_TEST_TMPDIR/b.md"
    [ "$status" -eq 1 ]
    [ "$(printf '%s\n' "$output" | grep -c 'b.md:')" -ge 3 ]
}

@test "the help outputs quoted in the correction sheets match the tools" {
    run env -u LAMBOOT_LIB_DIR python3 -I "$DOCS_REPO/tests/support/proof_blocks.py" "$DOCS_REPO"
    echo "$output"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}
