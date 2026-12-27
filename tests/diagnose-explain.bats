#!/usr/bin/env bats
# lamboot-diagnose explain ID prints the finding's page from the installed
# documentation directory or the checkout, offline (D5).

bats_require_minimum_version 1.5.0

setup() {
    lbt_need jq
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TOOL="$REPO/tools/lamboot-diagnose"
    export LAMBOOT_LIB_DIR="$REPO/lib" LAMBOOT_STRICT_JSON=1
    export TMPDIR="$BATS_TEST_TMPDIR" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR"
    export LAMBOOT_FINDINGS_DIR="$REPO/docs/findings"
}

@test "explain prints the page for a diagnose id, its first line naming the id" {
    run --separate-stderr "$TOOL" explain esp.free_space
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# esp.free_space" ]
    [[ "$output" == *"## What to do"* ]]
}

@test "every id diagnose and doctor can emit has a page that explain prints" {
    local id n=0
    while IFS= read -r id; do
        run --separate-stderr "$TOOL" explain "$id"
        [ "$status" -eq 0 ] || { echo "$id: exit $status: $stderr" >&2; return 1; }
        [ "$(printf '%s\n' "$output" | head -n 1)" = "# $id" ] || { echo "$id: wrong first line" >&2; return 1; }
        n=$((n + 1))
    done < <(jq -r '.ids[]? | select(.tool == "lamboot-diagnose" or .tool == "lamboot-doctor") | .id' "$REPO/docs/findings/catalog.json")
    [ "$n" -ge 40 ]
}

@test "explain works with the words in either order of flags, and a bare -- before the id" {
    run --separate-stderr "$TOOL" explain -- esp.free_space
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# esp.free_space" ]
}

@test "an id with no page is exit 1 and names the nearest ids" {
    run --separate-stderr "$TOOL" explain esp.free_spce
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"no findings page for 'esp.free_spce'"* ]]
    [[ "$stderr" == *"esp.free_space"* ]]
}

@test "an id that only fills a family's placeholder gets the family page" {
    run --separate-stderr "$TOOL" explain bls.0-rescue.valid
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# bls.ENTRY.valid" ]
    run --separate-stderr "$TOOL" explain bls.fedora-6.12.0-200.fc41.valid
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# bls.ENTRY.valid" ]
}

@test "a hostile id is refused with exit 1 and reads no file" {
    local id
    for id in '../../etc/passwd' 'a/b' '.hidden' '' 'x y' '$(touch MARKER)'; do
        run --separate-stderr "$TOOL" explain "$id"
        [ "$status" -eq 1 ] || { echo "'$id': exit $status" >&2; return 1; }
    done
    [ ! -e MARKER ]
}

@test "explain without an id is a usage error" {
    run --separate-stderr "$TOOL" explain
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"explain needs a finding id"* ]]
}

@test "with no pages installed it says so, exit 6, and points at the page's address" {
    mkdir -p "$BATS_TEST_TMPDIR/empty" "$BATS_TEST_TMPDIR/tree/tools"
    cp "$TOOL" "$BATS_TEST_TMPDIR/tree/tools/lamboot-diagnose"
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/empty-none" LAMBOOT_TOOLKIT_NO_SIBLINGS=1 "$BATS_TEST_TMPDIR/tree/tools/lamboot-diagnose" explain esp.free_space
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"findings pages aren't installed"* ]]
    [[ "$stderr" == *"/findings/esp.free_space/"* ]]
}

@test "the checkout's pages are found when nothing is installed" {
    run --separate-stderr env -u LAMBOOT_FINDINGS_DIR "$TOOL" explain esp.free_space
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# esp.free_space" ]
}

@test "--json is the envelope with the page's fields in data, and it validates" {
    run --separate-stderr "$TOOL" explain esp.free_space --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.tool == "lamboot-diagnose" and .data.id == "esp.free_space" and (.data.markdown | startswith("# esp.free_space")) and .data.meta.tool == "lamboot-diagnose" and (.data.url | endswith("/findings/esp.free_space/")) and (.data.summary | length > 0)' >/dev/null
    printf '%s' "$output" > "$BATS_TEST_TMPDIR/env.json"
    run python3 -I "$REPO/tests/support/jsonschema_lite.py" "$REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "a terminal escape in a page never reaches the terminal" {
    mkdir -p "$BATS_TEST_TMPDIR/pages"
    printf '# x.y\n\nhello \033[31mred\033[0m\r\n' > "$BATS_TEST_TMPDIR/pages/x.y.md"
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/pages" "$TOOL" explain x.y
    [ "$status" -eq 0 ]
    [[ "$output" != *$'\033'* ]]
    [[ "$output" != *$'\r'* ]]
    [[ "$output" == *"hello ?[31mred?[0m"* ]]
}

@test "explain is in the registry and in --help" {
    run "$TOOL" --dump-registry
    echo "$output" | jq -e '[.subcommands[].name] | index("explain") != null' >/dev/null
    run "$TOOL" --help
    [[ "$output" == *"explain"* ]]
}

@test "an instance of a family, VM 101's integration finding, gets the family page" {
    run --separate-stderr "$TOOL" explain fleet.vm.101.integration
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# fleet.vm.VMID.integration" ]
}

@test "explain --list prints the ids with pages, and an unknown id points at it" {
    run --separate-stderr "$TOOL" explain --list
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | grep -qx 'esp.free_space'
    run --separate-stderr "$TOOL" explain esp.free_spce
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"explain --list"* ]]
}
