#!/usr/bin/env bats
# policy-default.toml says what the doctor may do with every finding id, and
# --policy FILE can only make a row more conservative (O3). The siblings are
# stubs that record their arguments and diagnose is canned.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    POLICY="$DC_REPO/policy-default.toml"
    CATALOG="$DC_REPO/docs/findings/catalog.json"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

# tomllib came with Python 3.11; python3-tomli is the same reader before that.
need_toml_reader() {
    python3 -I -c 'import tomllib' 2>/dev/null || python3 -I -c 'import tomli' 2>/dev/null \
        || skip "no TOML reader: Python 3.11 or python3-tomli"
}

# check_rows CATALOG POLICY: print every problem between the catalog and the
# policy file, one per line.
check_rows() {
    python3 -I - "$1" "$2" <<'PY'
import json, re, sys
try:
    import tomllib
except ImportError:
    import tomli as tomllib
cat = json.load(open(sys.argv[1]))
pol = tomllib.load(open(sys.argv[2], "rb"))
rows = {k: v for k, v in pol.items() if isinstance(v, dict)}
want = [e["id"] for e in cat["ids"]] + [f["id"] for f in cat["families"]]
for i in want:
    if i not in rows:
        print("no row for %s: add\n[\"%s\"]\nmode = \"manual-only\"\nrisk = \"safe\"\ntool = \"none\"\nwhy = \"...\"" % (i, i))
for k in rows:
    if k not in want:
        print("a row for %s, which no tool emits" % k)
for k, r in rows.items():
    if r.get("mode") not in ("auto-safe", "ask", "manual-only"): print("%s: bad mode %r" % (k, r.get("mode")))
    if r.get("risk") not in ("safe", "moderate", "destructive"): print("%s: bad risk %r" % (k, r.get("risk")))
    if not re.fullmatch(r"[a-z][a-z0-9-]*", str(r.get("tool", ""))): print("%s: bad tool %r" % (k, r.get("tool")))
    if not r.get("why"): print("%s: no why" % k)
PY
}

@test "every finding id and family in the catalog has a policy row, and no row is left over" {
    need_toml_reader
    run check_rows "$CATALOG" "$POLICY"
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

@test "the completeness check fails and names the id when a row is missing" {
    need_toml_reader
    jq '.ids += [{"id":"newcheck.something","tool":"lamboot-diagnose"}]' "$CATALOG" > "$BATS_TEST_TMPDIR/catalog.json"
    run check_rows "$BATS_TEST_TMPDIR/catalog.json" "$POLICY"
    [[ "$output" == *"no row for newcheck.something"* ]]
}

@test "the completeness check fails when a row names an id nothing emits" {
    need_toml_reader
    { cat "$POLICY"; printf '\n["gone.id"]\nmode = "manual-only"\nrisk = "safe"\ntool = "none"\nwhy = "x"\n'; } > "$BATS_TEST_TMPDIR/policy.toml"
    run check_rows "$CATALOG" "$BATS_TEST_TMPDIR/policy.toml"
    [[ "$output" == *"a row for gone.id"* ]]
}

# run_doctor FINDING... -- ARGS...
run_doctor() {
    local findings="[" first=1
    while [[ $# -gt 0 && "$1" != "--" ]]; do
        [[ $first -eq 1 ]] || findings+=","
        findings+="$1"; first=0; shift
    done
    findings+="]"
    shift
    dc_canned_diagnose "$findings"
    run --separate-stderr lamboot-doctor-driver "$@" </dev/null
}

@test "an auto-safe row is applied under --auto" {
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --json
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "an ask row is not answered by --auto, and is by --yes" {
    local f
    f=$(dc_finding vm.lamboot_crash_counter error fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -eq 2 ]
    run_doctor "$f" -- --yes --json
    grep -qx '\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a manual-only row is shown and never run, under every flag" {
    local f
    f=$(dc_finding esp.free_space error fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --yes --force --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "an id with no row is never acted on" {
    run_doctor "$(dc_finding brand.new_check error fail '["lamboot-repair"]' moderate)" -- --auto --yes --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -eq 2 ]
}

@test "a family row covers an id that fills its variable word" {
    dc_recording_stub dnf
    local f
    f=$(dc_finding capcheck.domain.boot.cfg error fail '["dnf","reinstall","kernel"]' safe)
    # the diagnose stream is not allowed to reach a package manager, the id's row is the capcheck family's
    run_doctor "$f" -- --auto --json
    [ ! -e "$BATS_TEST_TMPDIR/dnf.log" ]
}

@test "a row's risk raises what --risk-limit judges" {
    printf '["fstab.esp_entry"]\nrisk = "destructive"\n' > "$BATS_TEST_TMPDIR/p.toml"; chmod 600 "$BATS_TEST_TMPDIR/p.toml"
    local f
    f=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' safe)
    run_doctor "$f" -- --auto --policy "$BATS_TEST_TMPDIR/p.toml" --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "a critical step needs the typed word even when its row says auto-safe" {
    awk 'BEGIN{r=0} /^\["bootloader.count"\]/ {r=1} r && /^mode =/ {print "mode = \"auto-safe\""; r=0; next} {print}' "$POLICY" > "$BATS_TEST_TMPDIR/loose-default.toml"
    chmod 600 "$BATS_TEST_TMPDIR/loose-default.toml"
    cat >> "$DC_OVERRIDES" <<OVR
_policy_default_path() { printf '%s' '$BATS_TEST_TMPDIR/loose-default.toml'; }
OVR
    grep -A1 '^\["bootloader.count"\]' "$BATS_TEST_TMPDIR/loose-default.toml" | grep -q 'auto-safe'
    run_doctor "$(dc_finding bootloader.count critical fail '["lamboot-repair"]' moderate)" -- --auto --yes --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -eq 2 ]
}

# policy_file TEXT: write a user policy and print its path.
policy_file() {
    printf '%b' "$1" > "$BATS_TEST_TMPDIR/user.toml"
    chmod 600 "$BATS_TEST_TMPDIR/user.toml"
}

@test "--policy can make a row more conservative" {
    policy_file '["fstab.esp_entry"]\nmode = "manual-only"\n'
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --policy "$BATS_TEST_TMPDIR/user.toml" --json
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    [ "$status" -eq 2 ]
}

@test "--policy that loosens a row is refused with exit 4 and nothing runs" {
    policy_file '["esp.free_space"]\nmode = "auto-safe"\n'
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --policy "$BATS_TEST_TMPDIR/user.toml" --json
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"would loosen"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "--policy that lowers a row's risk is refused" {
    policy_file '["fstab.esp_entry"]\nrisk = "safe"\n'
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --policy "$BATS_TEST_TMPDIR/user.toml" --json
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"would loosen"* ]]
}

@test "--policy can't loosen a critical finding's row" {
    policy_file '["bootloader.count"]\nmode = "auto-safe"\n'
    run_doctor -- --auto --policy "$BATS_TEST_TMPDIR/user.toml" --json
    [ "$status" -eq 4 ]
}

@test "--policy refuses an unknown id, an unknown key, a bad value and bad syntax" {
    local text
    for text in '["no.such.id"]\nmode = "ask"\n' '["fstab.esp_entry"]\ntool = "sh"\n' '["fstab.esp_entry"]\nmode = "sometimes"\n' 'mode = "ask"\n' '["fstab.esp_entry"\nmode = "ask"\n' '["fstab.esp_entry"]\nmode = ask\n' '["fstab.esp_entry"]\nmode = "ask"\n["fstab.esp_entry"]\nmode = "ask"\n'; do
        policy_file "$text"
        run_doctor -- --policy "$BATS_TEST_TMPDIR/user.toml" --json
        [ "$status" -eq 4 ] || { echo "accepted: $text" >&2; return 1; }
    done
}

@test "--policy refuses a file that isn't a plain, private, small regular file" {
    policy_file '["fstab.esp_entry"]\nmode = "ask"\n'
    chmod 666 "$BATS_TEST_TMPDIR/user.toml"
    run_doctor -- --policy "$BATS_TEST_TMPDIR/user.toml" --json
    [ "$status" -eq 4 ]
    ln -sf "$BATS_TEST_TMPDIR/user.toml" "$BATS_TEST_TMPDIR/link.toml"; chmod 600 "$BATS_TEST_TMPDIR/user.toml"
    run_doctor -- --policy "$BATS_TEST_TMPDIR/link.toml" --json
    [ "$status" -eq 4 ]
    run_doctor -- --policy "$BATS_TEST_TMPDIR" --json
    [ "$status" -eq 4 ]
    run_doctor -- --policy "$BATS_TEST_TMPDIR/missing.toml" --json
    [ "$status" -eq 4 ]
    head -c 70000 /dev/zero | tr '\0' '#' > "$BATS_TEST_TMPDIR/big.toml"; chmod 600 "$BATS_TEST_TMPDIR/big.toml"
    run_doctor -- --policy "$BATS_TEST_TMPDIR/big.toml" --json
    [ "$status" -eq 4 ]
}

@test "--policy with no value is a usage error" {
    run_doctor -- --policy
    [ "$status" -eq 1 ]
}

@test "a missing default policy is exit 7, not a doctor that acts without rules" {
    cat >> "$DC_OVERRIDES" <<OVR
_policy_default_path() { return 1; }
OVR
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --json
    [ "$status" -eq 7 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "the message for a missing default policy says where it was looked for" {
    cat >> "$DC_OVERRIDES" <<OVR
_policy_default_candidates() { printf '%s\\n' /nonexistent/first/policy-default.toml /nonexistent/second/policy-default.toml; }
OVR
    run_doctor "$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)" -- --auto --json
    [ "$status" -eq 7 ]
    [[ "$stderr$output" == *"looked for /nonexistent/first/policy-default.toml, /nonexistent/second/policy-default.toml"* ]]
}

@test "--policy is in the registry" {
    run env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-doctor" --dump-registry
    echo "$output" | jq -e '[.subcommands[] | select(.name == "check") | .args[].name] | any(startswith("--policy"))' >/dev/null
}
