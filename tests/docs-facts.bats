#!/usr/bin/env bats
# What the reader documents say about names, links, versions, subcommands,
# offline forms and exit codes matches the code.

bats_require_minimum_version 1.5.0

load support/docs-files

@test "every lamboot-* name in a reader document is a real tool, library or package" {
    run docs_lint names "${USER_DOCS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "every relative link between documents resolves" {
    run docs_lint links "${USER_DOCS[@]}" "${DEV_DOCS[@]}" "${SPECS[@]}" "${SHEETS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "no reader document names a version this tree doesn't report" {
    run docs_lint versions "${USER_DOCS[@]}"
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "a version string is accepted only for a tool, the toolkit, a bundled binary or a planned release" {
    printf '%s\n' 'lamboot-tools 9.9.9 is out.' 'The offline form is planned for 0.11.0.' 'Kernel 6.8.12-amd64 boots.' > "$BATS_TEST_TMPDIR/v.md"
    run docs_lint versions "$BATS_TEST_TMPDIR/v.md"
    [ "$status" -eq 1 ]
    [ "$(printf '%s\n' "$output" | wc -l)" -eq 1 ]
    [[ "$output" == *"version 9.9.9"* ]]
}

@test "the README subcommand block equals the registries, in both directions" {
    run docs_lint glance README.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the offline table of the CLI contract equals the registries' offline flags" {
    lbt_dev_only docs/CLI-CONTRACTS.md
    run docs_lint offline docs/CLI-CONTRACTS.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "EXIT-CODES.md and the CLI contract name the same codes as the library, and the reverse" {
    lbt_dev_only docs/CLI-CONTRACTS.md
    run docs_lint exitcodes docs/EXIT-CODES.md docs/CLI-CONTRACTS.md
    echo "$output"
    [ "$status" -eq 0 ]
}

@test "the exit-code checker notices a changed number and a missing row" {
    lbt_dev_only docs/CLI-CONTRACTS.md
    grep -v 'EXIT_BUSY' "$DOCS_REPO/docs/EXIT-CODES.md" | python3 -c 'import sys; sys.stdout.write(sys.stdin.read().replace("| 3 | `EXIT_NOOP`", "| 9 | `EXIT_NOOP`"))' > "$BATS_TEST_TMPDIR/ec.md"
    run docs_lint exitcodes "$BATS_TEST_TMPDIR/ec.md"
    [ "$status" -eq 1 ]
    [[ "$output" == *"EXIT_NOOP=9 in the document, 3 in the library"* ]]
    [[ "$output" == *"EXIT_BUSY=8 is in the library and not in the table"* ]]
}

@test "the library's exit codes are the ones the reader documents print for the usage and missing-library cases" {
    run -127 bash -c 'LAMBOOT_LIB_DIR=/nonexistent "$1/tools/lamboot-esp" --version' _ "$DOCS_REPO"
    run -1 bash -c 'LAMBOOT_LIB_DIR="$1/lib" "$1/tools/lamboot-esp" --bogus' _ "$DOCS_REPO"
}
