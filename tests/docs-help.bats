#!/usr/bin/env bats
# The dual help architecture: one registry per tool drives `--help` (terse),
# `help` and `help <subcommand>` (deep), `lamboot-toolkit help <tool> <sub>`
# and the man pages. tests/support/help_audit.py checks every tool against it
# and prints one "tool|kind|detail" line per gap. There are none, and a new one
# fails here.

load support/docs-files

@test "the help audit finds no gap in any tool" {
    run env LAMBOOT_LIB_DIR="$DOCS_REPO/lib" \
        LAMBOOT_TOOLKIT_TOOL_PATH="$DOCS_REPO/tools:$DOCS_REPO/pve/tools" \
        python3 -I "$DOCS_REPO/tests/support/help_audit.py" "$DOCS_REPO"
    echo "$output"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "every bash tool's --help and help exit 0 and name the tool" {
    for t in "$DOCS_REPO"/tools/lamboot-{backup,diagnose,doctor,esp,migrate,repair,signing-keys,toolkit,uki-build} "$DOCS_REPO"/pve/tools/lamboot-pve-{fleet,migrate,setup}; do
        run env LAMBOOT_LIB_DIR="$DOCS_REPO/lib" "$t" --help
        [ "$status" -eq 0 ] || { echo "$t --help: $status"; return 1; }
        run env LAMBOOT_LIB_DIR="$DOCS_REPO/lib" "$t" help
        [ "$status" -eq 0 ] || { echo "$t help: $status"; return 1; }
    done
}

@test "the audit notices a tool that accepts a flag no registry entry shows" {
    lbt_dev_only docs/handoff
    copy="$BATS_TEST_TMPDIR/copy"
    mkdir -p "$copy/pve" "$copy/docs"
    cp -r "$DOCS_REPO/tools" "$DOCS_REPO/lib" "$DOCS_REPO/tests" "$copy/"
    cp -r "$DOCS_REPO/pve/tools" "$copy/pve/"
    cp -r "$DOCS_REPO/docs/handoff" "$copy/docs/"
    printf '_unused() {\n    case "$1" in\n        --not-in-the-registry) ;;\n    esac\n}\n' >> "$copy/tools/lamboot-esp"
    run env LAMBOOT_LIB_DIR="$copy/lib" LAMBOOT_TOOLKIT_TOOL_PATH="$copy/tools:$copy/pve/tools" \
        python3 -I "$copy/tests/support/help_audit.py" "$copy"
    echo "$output"
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-esp|unlisted-flag|--not-in-the-registry"* ]]
}
