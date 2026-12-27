#!/usr/bin/env bats
# lamboot-toolkit as the suite's one entry point: the inventory (list, status,
# verify), the commands that hand over to a tool (run, doctor, help) and the
# ones that read the installed pages (explain, update). Every tool here is a
# stub on a private PATH, so nothing depends on what the test machine has.

bats_require_minimum_version 1.5.0

setup() {
    lbt_need jq
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    TOOLKIT="$REPO/tools/lamboot-toolkit"
    export LAMBOOT_LIB_DIR="$REPO/lib"
    export LAMBOOT_TOOLKIT_NO_SIBLINGS=1
    export LAMBOOT_STRICT_JSON=1
    export TMPDIR="$BATS_TEST_TMPDIR" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR"
    BIN="$BATS_TEST_TMPDIR/bin"
    LOGS="$BATS_TEST_TMPDIR/logs"
    mkdir -p "$BIN" "$LOGS"
    # The dispatcher itself runs from the repo; the tools it finds are the stubs.
    export LAMBOOT_TOOLKIT_TOOL_PATH="$BIN"
}

# mk_tool NAME VERSION [TOOLKIT_VERSION [MATURITY]]
mk_tool() {
    local name="$1" ver="$2" tkv="${3:-$(toolkit_version)}" mat="${4:-stable}"
    cat > "$BIN/$name" <<STUB
#!/bin/bash
case "\$1" in
    --version) echo "$name $ver (lamboot-tools $tkv)" ;;
    --dump-registry) echo '{"tool":"$name","subcommands":[{"name":"x","maturity":"$mat"}]}' ;;
    help) shift; echo "help of $name \$*" ;;
    *) { printf '[%s]' "\$@"; printf '\n'; } >> "$LOGS/$name.log"; echo "$name ran" ;;
esac
STUB
    chmod +x "$BIN/$name"
}

toolkit_version() { "$TOOLKIT" --version | head -1 | awk '{print $2}'; }

CORE="lamboot-diagnose lamboot-esp lamboot-backup lamboot-repair lamboot-migrate lamboot-doctor lamboot-inspect lamboot-uki-build lamboot-signing-keys lamboot-nvram lamboot-capcheck lamboot-reader"
PVE="lamboot-pve-setup lamboot-pve-fleet lamboot-pve-migrate lamboot-pve-monitor lamboot-pve-ovmf-vars"

mk_all() {
    local t
    for t in $CORE $PVE; do mk_tool "$t" 1.2.3; done
}

@test "list names all eighteen tools, installed or not (T1)" {
    mk_tool lamboot-diagnose 0.8.0
    run --separate-stderr "$TOOLKIT" list
    [ "$status" -eq 0 ]
    local t
    for t in $CORE $PVE lamboot-toolkit; do [[ "$output" == *"$t"* ]] || { echo "missing $t" >&2; return 1; }; done
    [[ "$output" == *"lamboot-diagnose"*"0.8.0"* ]]
    [[ "$output" == *"lamboot-esp"*"not installed"* ]]
}

@test "list --json is an envelope with data.tools of 18, and it validates against the schema" {
    mk_tool lamboot-diagnose 0.8.0 "$(toolkit_version)" beta
    run --separate-stderr "$TOOLKIT" list --json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | python3 -I -m json.tool >/dev/null
    echo "$output" | jq -e '.tool == "lamboot-toolkit" and (.data.tools | length) == 18 and ([.data.tools[].name] | index("lamboot-nvram") != null) and ([.data.tools[].name] | index("lamboot-capcheck") != null)' >/dev/null
    echo "$output" | jq -e '.data.tools[] | select(.name == "lamboot-diagnose") | .installed == true and .version == "0.8.0" and .maturity == "beta" and .package == "core" and (.path | endswith("/lamboot-diagnose"))' >/dev/null
    echo "$output" | jq -e '.data.tools[] | select(.name == "lamboot-esp") | .installed == false and .path == null and .version == null' >/dev/null
    echo "$output" | jq -e '.data.tools[] | select(.name == "lamboot-pve-fleet") | .package == "pve"' >/dev/null
    printf '%s' "$output" > "$BATS_TEST_TMPDIR/env.json"
    run python3 -I "$REPO/tests/support/jsonschema_lite.py" "$REPO/lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
    [ "$status" -eq 0 ]
}

@test "status --json is valid JSON with the same inventory (T1)" {
    mk_all
    run --separate-stderr "$TOOLKIT" status --json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | python3 -I -m json.tool >/dev/null
    echo "$output" | jq -e '(.data.tools | length) == 18 and ([.data.tools[] | select(.installed)] | length) == 18' >/dev/null
    [ "$(echo "$output" | jq '[.findings[] | select(.id == "toolkit.mixed_versions")] | length')" -eq 0 ]
}

@test "status flags tools built for another toolkit version, in text and in JSON (T2-19)" {
    mk_all
    mk_tool lamboot-esp 0.3.0 0.3.0
    run --separate-stderr "$TOOLKIT" status --json
    echo "$output" | jq -e '.findings[] | select(.id == "toolkit.mixed_versions") | .severity == "warning" and (.message | test("lamboot-esp"))' >/dev/null
    run --separate-stderr "$TOOLKIT" status --no-color
    [[ "$output" == *"Core tools:"* && "$output" == *"Proxmox VE companion tools:"* ]]
    [[ "$output" == *"Tool versions are mixed"* ]]
    [ "$status" -eq 0 ]
}

@test "status lists lamboot-nvram, lamboot-capcheck, lamboot-reader, lamboot-pve-migrate and the toolkit itself (T2-19)" {
    run --separate-stderr "$TOOLKIT" status
    local t
    for t in lamboot-nvram lamboot-capcheck lamboot-reader lamboot-pve-migrate lamboot-toolkit; do
        [[ "$output" == *"$t"* ]] || { echo "missing $t" >&2; return 1; }
    done
}

@test "run starts a lamboot-* tool with its own flags, with or without the prefix" {
    mk_all
    run --separate-stderr "$TOOLKIT" run diagnose --json --category esp
    [ "$status" -eq 0 ]
    [ "$output" = "lamboot-diagnose ran" ]
    grep -qx '\[--json\]\[--category\]\[esp\]' "$LOGS/lamboot-diagnose.log"
    run --separate-stderr "$TOOLKIT" run lamboot-esp check
    [ "$output" = "lamboot-esp ran" ]
}

@test "run refuses anything that isn't a lamboot-* tool: a program, a path, a traversal (T2-19)" {
    local arg
    printf '#!/bin/bash\necho RAN >> %s/echo.log\n' "$LOGS" > "$BIN/echo"; chmod +x "$BIN/echo"
    printf '#!/bin/bash\necho RAN >> %s/lamboot-.log\n' "$LOGS" > "$BIN/lamboot-"; chmod +x "$BIN/lamboot-"
    for arg in echo /bin/echo ../tools/lamboot-diagnose 'x;touch MARKER' ''; do
        run --separate-stderr "$TOOLKIT" run "$arg" hi
        [ "$status" -eq 1 ] || { echo "'$arg': $status" >&2; return 1; }
    done
    [ ! -e "$LOGS/echo.log" ]
    [ ! -e "$LOGS/lamboot-.log" ]
    [ ! -e MARKER ]
}

@test "help <tool> hands over to the tool's own help, and help of anything else is unknown" {
    mk_all
    run --separate-stderr "$TOOLKIT" help diagnose
    [ "$output" = "help of lamboot-diagnose " ]
    run --separate-stderr "$TOOLKIT" help sh
    [ "$status" -eq 1 ]
}

@test "doctor is lamboot-doctor with the same arguments (O1)" {
    mk_all
    run --separate-stderr "$TOOLKIT" doctor --dry-run --json
    [ "$status" -eq 0 ]
    grep -qx '\[--dry-run\]\[--json\]' "$LOGS/lamboot-doctor.log"
}

@test "verify is exit 0 with every core tool present and answering, and 2 with one missing (T2-19)" {
    mk_all
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 0 ]
    [[ "$output" == *"shared library"* && "$output" == *"13 core tools installed and responsive"* ]]
    rm "$BIN/lamboot-esp"
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"core tools missing: lamboot-esp"* ]]
    run --separate-stderr "$TOOLKIT" verify --json
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.exit_code == 2 and (.findings[] | select(.id == "toolkit.verify.tool_missing") | .severity == "error" and .context.tool == "lamboot-esp")' >/dev/null
}

@test "verify says a tool that doesn't answer --version is not responsive" {
    mk_all
    printf '#!/bin/bash\nexit 1\n' > "$BIN/lamboot-repair"
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"did not answer --version: lamboot-repair"* ]]
}

@test "the Proxmox tools being absent is not a verify failure" {
    local t
    for t in $CORE; do mk_tool "$t" 1.2.3; done
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 0 ]
}

@test "explain prints the findings page, flat or in its category directory" {
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$REPO/docs/findings" "$TOOLKIT" explain esp.free_space
    [ "$status" -eq 0 ]
    [[ "$output" == *"esp.free_space"* ]]
    mkdir -p "$BATS_TEST_TMPDIR/pages"
    printf '# kernel.count\n' > "$BATS_TEST_TMPDIR/pages/kernel.count.md"
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/pages" "$TOOLKIT" explain kernel.count
    [ "$output" = "# kernel.count" ]
}

@test "explain: an id with no page is exit 1, no installed pages is exit 6, a hostile id is refused" {
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$REPO/docs/findings" "$TOOLKIT" explain no.such_finding
    [ "$status" -eq 1 ]
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$BATS_TEST_TMPDIR/none" "$TOOLKIT" explain esp.free_space
    [ "$status" -eq 6 ]
    run --separate-stderr env LAMBOOT_FINDINGS_DIR="$REPO/docs/findings" "$TOOLKIT" explain '../../etc/passwd'
    [ "$status" -eq 1 ]
}

@test "update --check prints the current version, exits 6, and makes no network connection" {
    local t
    for t in curl wget nc ssh python3; do
        printf '#!/bin/bash\necho "%s" >> %s/net.log\nexit 1\n' "$t" "$LOGS" > "$BIN/$t"; chmod +x "$BIN/$t"
    done
    run --separate-stderr "$TOOLKIT" update --check
    [ "$status" -eq 6 ]
    [[ "$output" == "lamboot-toolkit "* ]]
    [[ "$stderr" == *"not available in this build"* ]]
    [ ! -e "$LOGS/net.log" ]
    run --separate-stderr "$TOOLKIT" update
    [ "$status" -eq 1 ]
}

@test "--json-schema is the toolkit's own schema and --dump-registry lists every subcommand (T5-06)" {
    run --separate-stderr "$TOOLKIT" --json-schema
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.properties.tool.const == "lamboot-toolkit"' >/dev/null
    run --separate-stderr "$TOOLKIT" --dump-registry
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.tool == "lamboot-toolkit" and ([.subcommands[].name] | contains(["list","status","run","doctor","explain","update","verify","version","help"]))' >/dev/null
}

@test "a bare -- ends the options" {
    run --separate-stderr "$TOOLKIT" --dry-run -- status
    [ "$status" -eq 0 ]
}

@test "a trailing option with no value or an unknown option is exit 1, not a spin" {
    run --separate-stderr timeout 5 "$TOOLKIT" --bogus
    [ "$status" -eq 1 ]
    run --separate-stderr timeout 5 "$TOOLKIT" list --bogus
    [ "$status" -eq 1 ]
}

@test "--version still lists the installed tool versions" {
    mk_tool lamboot-diagnose 0.8.0
    run --separate-stderr "$TOOLKIT" --version
    [ "$status" -eq 0 ]
    [[ "$output" == *"Installed tool versions"* && "$output" == *"lamboot-diagnose"*"0.8.0"* ]]
}

@test "every --json output of the toolkit parses with python -I -m json.tool" {
    mk_all
    local c
    for c in "list --json" "status --json" "verify --json" "--json list"; do
        # shellcheck disable=SC2086
        run --separate-stderr "$TOOLKIT" $c
        printf '%s' "$output" | python3 -I -m json.tool >/dev/null || { echo "$c" >&2; return 1; }
    done
}

@test "verify reports a tool the package leaves out on purpose as optional, and exits 0" {
    mk_all
    rm "$BIN/lamboot-inspect" "$BIN/lamboot-capcheck" "$BIN/lamboot-reader"
    mkdir "$BATS_TEST_TMPDIR/lib"
    cp "$REPO"/lib/lamboot-toolkit-*.sh "$BATS_TEST_TMPDIR/lib/"
    export LAMBOOT_LIB_DIR="$BATS_TEST_TMPDIR/lib"
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 2 ]
    printf '%s\n' lamboot-inspect lamboot-capcheck lamboot-reader > "$LAMBOOT_LIB_DIR/tools-left-out"
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 0 ] || { echo "$stderr"; return 1; }
    [[ "$output" == *"optional"*"lamboot-inspect, lamboot-capcheck, lamboot-reader"* ]]
    run --separate-stderr "$TOOLKIT" verify --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '[.findings[] | select(.id == "toolkit.verify.tool_left_out") | .context.tool] | length == 3' >/dev/null
    # any other missing tool is still a broken install
    rm "$BIN/lamboot-esp"
    run --separate-stderr "$TOOLKIT" verify
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"core tools missing: lamboot-esp" ]]
}

@test "the Debian main package writes down the three tools it leaves out" {
    grep -q 'lamboot-inspect lamboot-capcheck lamboot-reader.*/usr/lib/lamboot-tools/tools-left-out' \
        "$REPO/packaging/debian-main/debian/rules"
}
