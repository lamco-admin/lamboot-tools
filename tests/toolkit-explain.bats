#!/usr/bin/env bats
# lamboot-toolkit explain ID prints any tool's finding page, from the installed
# pages or the checkout, with a clear message when none are installed (D5).

bats_require_minimum_version 1.5.0

setup() {
    lbt_need jq
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TOOLKIT="$REPO/tools/lamboot-toolkit"
    export LAMBOOT_LIB_DIR="$REPO/lib" LAMBOOT_STRICT_JSON=1 LAMBOOT_TOOLKIT_NO_SIBLINGS=1
    export TMPDIR="$BATS_TEST_TMPDIR" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR"
    export LAMBOOT_FINDINGS_DIR="$REPO/docs/findings"
}

@test "explain prints the page of an id from any tool" {
    local id
    for id in esp.free_space migrate.verify.boot_mode backup.save.complete keys.status.mode; do
        [ -f "$REPO/docs/findings/$id.md" ] || continue
        run --separate-stderr "$TOOLKIT" explain "$id"
        [ "$status" -eq 0 ] || { echo "$id: exit $status" >&2; return 1; }
        [ "$(printf '%s\n' "$output" | head -n 1)" = "# $id" ]
    done
}

@test "an unknown id is exit 1 with the nearest ids" {
    run --separate-stderr "$TOOLKIT" explain esp.free_spce
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"no findings page for 'esp.free_spce'"* ]]
    [[ "$stderr" == *"esp.free_space"* ]]
}

@test "a family member gets the family's page" {
    run --separate-stderr "$TOOLKIT" explain fleet.vm.201.integration
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# fleet.vm.VMID.integration" ]
}

@test "hostile ids are refused" {
    local id
    for id in '../../etc/passwd' 'a/b' '.hidden' 'x y'; do
        run --separate-stderr "$TOOLKIT" explain "$id"
        [ "$status" -eq 1 ] || { echo "'$id': exit $status" >&2; return 1; }
    done
}

@test "with no pages installed the message says where they would be and where to read the page" {
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/none" "$TOOLKIT" explain esp.free_space
    [ "$status" -eq 6 ]
    [[ "$stderr" == *"findings pages aren't installed"* ]]
    [[ "$stderr" == *"$BATS_TEST_TMPDIR/none"* ]]
    [[ "$stderr" == *"/findings/esp.free_space/"* ]]
}

@test "--json is the envelope with the page's fields in data" {
    run --separate-stderr "$TOOLKIT" explain esp.free_space --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.tool == "lamboot-toolkit" and .data.id == "esp.free_space" and (.data.markdown | startswith("# esp.free_space")) and .data.meta.tool == "lamboot-diagnose"' >/dev/null
    printf '%s' "$output" > "$BATS_TEST_TMPDIR/env.json"
    run python3 -I "$REPO/tests/support/jsonschema_lite.py" "$REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "a terminal escape in a page never reaches the terminal" {
    mkdir -p "$BATS_TEST_TMPDIR/pages"
    printf '# x.y\n\nhello \033[31mred\r\n' > "$BATS_TEST_TMPDIR/pages/x.y.md"
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/pages" "$TOOLKIT" explain x.y
    [[ "$output" != *$'\033'* ]]
    [[ "$output" != *$'\r'* ]]
}

@test "diagnose and the toolkit print the same page" {
    run --separate-stderr "$TOOLKIT" explain esp.free_space
    local a="$output"
    run --separate-stderr "$REPO/tools/lamboot-diagnose" explain esp.free_space
    [ "$output" = "$a" ]
}

# A library tree whose family table names a page with no upper-case placeholder
# in its name, which the old name matching can't see.
table_tree() {
    cp -r "$REPO/lib" "$BATS_TEST_TMPDIR/lib"
    { printf 'family\t^zzz\\.[0-9]+$\tzzz.instances\n'; cat "$REPO/lib/lamboot-finding-families.tsv"; } > "$BATS_TEST_TMPDIR/lib/lamboot-finding-families.tsv"
    mkdir -p "$BATS_TEST_TMPDIR/pages"
    printf '# zzz.instances\n\nThe page of the family.\n' > "$BATS_TEST_TMPDIR/pages/zzz.instances.md"
    export LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/lib" LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/pages"
}

@test "an instance id gets the page the library's table names for it" {
    table_tree
    run --separate-stderr "$TOOLKIT" explain zzz.42
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# zzz.instances" ]
}

@test "the instance ids the lab used resolve: VM 101's integration finding and a quirk id" {
    run --separate-stderr "$TOOLKIT" explain fleet.vm.101.integration
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# fleet.vm.VMID.integration" ]
    run --separate-stderr "$TOOLKIT" explain capcheck.quirk.qemu-q35-shpchp-error-16-benign
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | head -n 1)" = "# capcheck.quirk.QUIRK" ]
}

@test "an unknown id says so and points at explain --list and the nearest ids" {
    run --separate-stderr "$TOOLKIT" explain esp.free_spce
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"no findings page for 'esp.free_spce'"* ]]
    [[ "$stderr" == *"lamboot-toolkit explain --list"* ]]
    [[ "$stderr" == *"esp.free_space"* ]]
}

@test "explain --list prints every id that has a page, and --json the same with a count" {
    run --separate-stderr "$TOOLKIT" explain --list
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | grep -qx 'esp.free_space'
    ! printf '%s\n' "$output" | grep -qx 'INDEX'
    local n
    n=$(printf '%s\n' "$output" | wc -l)
    run --separate-stderr "$TOOLKIT" explain --list --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s' "$output" | jq -r '.data.count')" = "$n" ]
    printf '%s' "$output" | jq -e '.data.ids | index("esp.free_space") != null' >/dev/null
}

@test "explain --list takes no id, and with no pages installed it exits 6" {
    run --separate-stderr "$TOOLKIT" explain --list esp.free_space
    [ "$status" -eq 1 ]
    LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/none" run --separate-stderr "$TOOLKIT" explain --list
    [ "$status" -eq 6 ]
}
