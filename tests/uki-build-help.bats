#!/usr/bin/env bats
# The help architecture of lamboot-uki-build: the registry is the one source, and
# `--help`, `help`, `help <subcommand>`, `lamboot-toolkit help uki-build
# <subcommand>`, `--dump-registry` and the man page agree with it. The audit
# (tests/support/keys-uki-help-audit.py) prints one line per gap and nothing when
# there is none: every subcommand has a summary, syntax, a parsing example,
# the offline and root markers, a valid maturity and see-also names that
# exist; every flag the parser accepts is in a registry entry and the other
# way around; every flag a subcommand takes is in that subcommand's entry; and
# no registry text names a private path, repository or internal id.

bats_require_minimum_version 1.5.0

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
TOOL="$REPO/tools/lamboot-uki-build"
AUDIT="$REPO/tests/support/keys-uki-help-audit.py"

setup() {
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    export LAMBOOT_LIB_DIR="$REPO/lib"
    export LAMBOOT_TOOLKIT_TOOL_PATH="$REPO/tools"
}

@test "the help audit finds no gap in lamboot-uki-build" {
    run python3 -I "$AUDIT" "$REPO" lamboot-uki-build
    echo "$output"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the audit notices a flag the parser accepts and no entry shows, and an example that doesn't parse" {
    mkdir -p "$BATS_TEST_TMPDIR/r/tools"
    ln -s "$REPO/lib" "$BATS_TEST_TMPDIR/r/lib"
    cp "$REPO/tools/lamboot-toolkit" "$BATS_TEST_TMPDIR/r/tools/"
    python3 - "$TOOL" "$BATS_TEST_TMPDIR/r/tools/lamboot-uki-build" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
# hide --stage-dir DIR: from every entry and give one example a flag nobody parses
s = re.sub(r'\n[^\n]*--arg "--stage-dir DIR:[^\n]*', '', s)
s = re.sub(r'--example "(sudo )?lamboot-uki-build install', lambda m: m.group(0) + ' --no-such-flag-4471', s, count=1)

open(sys.argv[2], 'w').write(s)
PY
    chmod +x "$BATS_TEST_TMPDIR/r/tools/lamboot-uki-build"
    run python3 -I "$AUDIT" "$BATS_TEST_TMPDIR/r" lamboot-uki-build
    [[ "$output" == *"bad-example|"* ]]
    [[ "$output" == *"unlisted-flag|"* ]]
    [[ "$output" == *"missing-flag|"* ]]
}

@test "--help and help list every subcommand with its summary, and exit 0" {
    run "$TOOL" --help
    [ "$status" -eq 0 ]
    first="$output"
    run "$TOOL" help
    [ "$status" -eq 0 ]
    [ "$output" = "$first" ]
    [[ "$output" == *"lamboot-uki-build"* ]]
    for name in $("$TOOL" --dump-registry | python3 -c 'import json,sys; print(" ".join(s["name"] for s in json.load(sys.stdin)["subcommands"]))'); do
        [[ "$output" == *"$name"* ]]
    done
}

@test "help <subcommand> exits 0 for every subcommand and says it has a syntax line, and an unknown one exits 1" {
    for name in $("$TOOL" --dump-registry | python3 -c 'import json,sys; print(" ".join(s["name"] for s in json.load(sys.stdin)["subcommands"]))'); do
        run "$TOOL" help "$name"
        [ "$status" -eq 0 ] || { echo "help $name: $status"; return 1; }
        [[ "$output" == *"SYNTAX:"* ]] || { echo "help $name has no SYNTAX"; return 1; }
    done
    run "$TOOL" help no-such-subcommand
    [ "$status" -eq 1 ]
}

@test "lamboot-toolkit help reaches every subcommand of lamboot-uki-build" {
    for name in $("$TOOL" --dump-registry | python3 -c 'import json,sys; print(" ".join(s["name"] for s in json.load(sys.stdin)["subcommands"]))'); do
        run "$REPO/tools/lamboot-toolkit" help uki-build "$name"
        [ "$status" -eq 0 ] || { echo "lamboot-toolkit help uki-build $name: $status"; return 1; }
        [[ "$output" == *"SYNTAX:"* ]]
    done
}

@test "--dump-registry is valid against the registry schema and names the tool" {
    run "$TOOL" --dump-registry
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/reg.json"
    run python3 "$REPO/tests/support/jsonschema_lite.py" "$REPO/tests/support/registry.schema.json" "$BATS_TEST_TMPDIR/reg.json"
    [ "$status" -eq 0 ]
    python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["tool"]=="lamboot-uki-build" and len(d["subcommands"])==8, (d["tool"], len(d["subcommands"]))' "$BATS_TEST_TMPDIR/reg.json"
}

@test "lamboot-uki-build has a committed man page that names every subcommand" {
    page="$REPO/man/lamboot-uki-build.1"
    [ -f "$page" ]
    for name in $("$TOOL" --dump-registry | python3 -c 'import json,sys; print(" ".join(s["name"] for s in json.load(sys.stdin)["subcommands"]))'); do
        grep -qF -- "${name//-/\\-}" "$page" || { echo "$name isn't in the man page"; return 1; }
    done
}

@test "the flags that were only in the parser are in the help of the subcommand that uses them" {
    run "$TOOL" help install
    [[ "$output" == *"--stage-dir DIR"* && "$output" == *"--passphrase-file PATH"* && "$output" == *"--key-uri URI"* ]]
    run "$TOOL" help sign
    [[ "$output" == *"--passphrase-file PATH"* ]]
    run "$TOOL" help install-hook
    [[ "$output" == *"--force"* && "$output" == *"--root DIR"* ]]
}

@test "build's --arch text reads as a sentence" {
    run "$TOOL" help build
    [[ "$output" != *"aarch64). architecture."* ]]
    [[ "$output" == *"Target architecture, x64 or aarch64"* ]]
}
