#!/usr/bin/env bats
# scripts/verify-claims.sh --gaps: "implemented / accepted but not built / not
# yet" per documented flag and subcommand, from each tool's registry and its
# spec. These tests run against a small fixture tree built here (a fake
# lamboot-esp, its spec and a claims list), so no result depends on how far any
# real tool has got. One smoke test runs the real tree and checks only its shape.

load support/helpers
load support/dev-only

setup() {
    lbt_isolate_env
    TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$TREE/scripts" "$TREE/tests/support" "$TREE/docs" "$TREE/tools" "$TREE/lib"
    cp "$LBT_REPO/lib/"*.sh "$TREE/lib/"
    cp "$LBT_REPO/scripts/verify-claims.sh" "$TREE/scripts/"
    cat > "$TREE/tools/lamboot-esp" <<'TOOL'
#!/bin/bash
if [[ "${1:-}" == "--dump-registry" ]]; then
    printf '%s\n' '{"subcommands":[{"name":"check","aliases":["chk"]},{"name":"clean","aliases":[]}]}'
    exit 0
fi
OPT_ALPHA=""; OPT_BETA=""
parse() {
    case "$1" in
        --alpha) OPT_ALPHA="$2"; return 2 ;;
        --beta)  OPT_BETA="$2"; return 2 ;;
    esac
}
parse "$@"
printf '%s\n' "$OPT_ALPHA"
[[ -n "$OPT_BETA" ]] && printf '%s\n' "--beta isn't built yet" >&2
TOOL
    chmod +x "$TREE/tools/lamboot-esp"
    cat > "$TREE/docs/SPEC-LAMBOOT-ESP.md" <<'SPEC'
# The fixture spec

```
lamboot-esp <subcommand> [options]

Subcommands:
  check        Verify the ESP
  clean        Remove stale files

Options:
  --alpha VALUE    Read and used
  --beta VALUE     Parsed, only warned about
```
SPEC
    : > "$TREE/tests/support/claims-not-yet.tsv"
    gaps() { bash "$TREE/scripts/verify-claims.sh" --gaps; }
}

@test "--gaps prints a table with implemented rows for what the registry and the parser have" {
    printf 'lamboot-esp\tflag\t--beta\taccepted\n' > "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *"### lamboot-esp (documented in SPEC-LAMBOOT-ESP.md)"* ]]
    [[ "$output" == *'| `check` | subcommand | implemented |'* ]]
    [[ "$output" == *'| `clean` | subcommand | implemented |'* ]]
    [[ "$output" == *'| `--alpha` | flag | implemented |'* ]]
}

@test "a flag the tool parses and only warns about is listed as accepted and shown as accepted, not built" {
    printf 'lamboot-esp\tflag\t--beta\taccepted\n' > "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `--beta` | flag | accepted, not built |'* ]]
    [[ "$output" == *"1 accepted but not built, 0 not yet, 0 unexplained"* ]]
}

@test "without the accepted listing, a parsed flag is implemented, as the check can't tell it warns" {
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `--beta` | flag | implemented |'* ]]
}

@test "a flag that is parsed and never used counts as not yet" {
    sed -i -E 's|(--beta VALUE.*)|\1\n  --dead VALUE     Parsed and never read|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    sed -i -E 's|(--beta\) .*)|\1\n        --dead)  OPT_DEAD="$2"; return 2 ;;|g' "$TREE/tools/lamboot-esp"
    printf 'lamboot-esp\tflag\t--dead\n' >> "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `--dead` | flag | not yet |'* ]]
}

@test "an accepted listing for a flag the tool doesn't parse at all fails" {
    sed -i -E 's|(--beta VALUE.*)|\1\n  --nowhere VALUE  Documented, not in the tool|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    printf 'lamboot-esp\tflag\t--nowhere\taccepted\n' >> "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -ne 0 ]
    [[ "$output" == *"--nowhere"*"doesn't parse it"* ]]
}

@test "a documented flag the tool does not have fails and is named" {
    sed -i -E 's|(--beta VALUE.*)|\1\n  --brand-new-flag    Something nobody built|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    run gaps
    [ "$status" -ne 0 ]
    [[ "$output" == *"--brand-new-flag"* ]]
}

@test "a documented subcommand the registry does not have fails" {
    sed -i -E 's|(  clean .*)|\1\n  vacuum       Not built|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    run gaps
    [ "$status" -ne 0 ]
    [[ "$output" == *"vacuum"* ]]
}

@test "an alias counts as the subcommand" {
    sed -i -E 's|(  clean .*)|\1\n  chk          Same as check|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `chk` | subcommand | implemented |'* ]]
}

@test "listing the missing item as not yet makes the gap check pass" {
    sed -i -E 's|(--beta VALUE.*)|\1\n  --brand-new-flag    Something nobody built|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    printf 'lamboot-esp\tflag\t--brand-new-flag\n' >> "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `--brand-new-flag` | flag | not yet |'* ]]
}

@test "a listed item that is implemented fails, so the list can't go stale" {
    printf 'lamboot-esp\tflag\t--alpha\n' >> "$TREE/tests/support/claims-not-yet.tsv"
    run gaps
    [ "$status" -ne 0 ]
    [[ "$output" == *"is implemented: remove it"* ]]
}

@test "a flag every tool shares through the library is implemented without a case of its own" {
    sed -i -E 's|(--beta VALUE.*)|\1\n  --json              Machine output|g' "$TREE/docs/SPEC-LAMBOOT-ESP.md"
    run gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *'| `--json` | flag | implemented |'* ]]
}

@test "without the specs in the tree the check is skipped, not failed" {
    rm "$TREE/docs/"SPEC-LAMBOOT-*.md
    run gaps
    [ "$status" -eq 0 ]
}

@test "the real tree: --gaps ends with a summary line and the default run reports the gap tables" {
    lbt_dev_only docs/SPEC-LAMBOOT-ESP.md
    run bash "$LBT_REPO/scripts/verify-claims.sh" --gaps
    [ "$status" -eq 0 ]
    [[ "$output" == *"documented items"*"unexplained"* ]]
    run bash "$LBT_REPO/scripts/verify-claims.sh"
    [ "$status" -eq 0 ]
    [[ "$output" == *"gap tables: "* ]]
    [[ "$output" == *"All claims backed."* ]]
}
