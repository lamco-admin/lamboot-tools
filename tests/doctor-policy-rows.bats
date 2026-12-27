#!/usr/bin/env bats
# Every row of policy-default.toml that lets the doctor act (auto-safe or ask)
# names a tool and a step the doctor can run: a plan for a fixture with that
# finding, at the severity the doctor acts on, reaches the sibling the row
# names. No row for an id that can be critical is auto-safe, and a row's why
# is one line.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    command -v jq >/dev/null 2>&1 || skip "jq not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    POLICY="$DC_REPO/policy-default.toml"
    CATALOG="$DC_REPO/docs/findings/catalog.json"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    dc_recording_stub update-grub
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

# tomllib came with Python 3.11; python3-tomli is the same reader before that.
need_toml_reader() {
    python3 -I -c 'import tomllib' 2>/dev/null || python3 -I -c 'import tomli' 2>/dev/null \
        || skip "no TOML reader: Python 3.11 or python3-tomli"
}

# rows MODE: "id<TAB>tool<TAB>severity" for every row with that mode, the
# severity being critical when the catalog has a critical site for the id and
# error otherwise.
rows() {
    python3 -I - "$CATALOG" "$POLICY" "$1" <<'PY'
import json, sys
try:
    import tomllib
except ImportError:
    import tomli as tomllib
cat = json.load(open(sys.argv[1]))
pol = tomllib.load(open(sys.argv[2], "rb"))
sev = {e["id"]: set(e["severities"]) for e in cat["ids"] + cat["families"]}
for k, v in pol.items():
    if isinstance(v, dict) and v.get("mode") == sys.argv[3]:
        print("%s\t%s\t%s" % (k, v["tool"], "critical" if "critical" in sev.get(k, ()) else "error"))
PY
}

@test "no row for an id that can be critical is auto-safe" {
    need_toml_reader
    run rows auto-safe
    [ "$status" -eq 0 ]
    ! printf '%s\n' "$output" | grep -q $'\tcritical$'
}

@test "every row has a one-line why of at most 200 characters" {
    need_toml_reader
    run python3 -I - "$POLICY" <<'PY'
import sys
try:
    import tomllib
except ImportError:
    import tomli as tomllib
bad = [k for k, v in tomllib.load(open(sys.argv[1], "rb")).items()
       if isinstance(v, dict) and not (0 < len(v.get("why", "")) <= 200 and "\n" not in v["why"])]
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "bad why: $output" >&2; return 1; }
}

@test "an auto-safe row for a lamboot-repair fix reaches lamboot-repair under --auto" {
    need_toml_reader
    local id tool sev argv f n=0
    while IFS=$'\t' read -r id tool sev; do
        [[ "$tool" == lamboot-repair ]] || continue
        rm -f "$BATS_TEST_TMPDIR/lamboot-repair.log"
        argv='["lamboot-repair"]'
        [[ "$id" == fstab.* ]] && argv='["lamboot-repair","--fix-fstab"]'
        f=$(dc_finding "$id" "$sev" fail "$argv" moderate)
        dc_canned_diagnose "[$f]"
        run --separate-stderr lamboot-doctor-driver --auto --json </dev/null
        [ -s "$BATS_TEST_TMPDIR/lamboot-repair.log" ] || { echo "$id: the doctor ran nothing" >&2; return 1; }
        n=$((n + 1))
    done < <(rows auto-safe)
    [ "$n" -ge 5 ]
}

@test "an ask row for a lamboot-repair fix reaches lamboot-repair under --yes and not under --auto" {
    need_toml_reader
    local id tool sev f n=0
    while IFS=$'\t' read -r id tool sev; do
        [[ "$tool" == lamboot-repair ]] || continue
        f=$(dc_finding "$id" "$sev" fail '["lamboot-repair"]' moderate)
        dc_canned_diagnose "[$f]"
        rm -f "$BATS_TEST_TMPDIR/lamboot-repair.log"
        run --separate-stderr lamboot-doctor-driver --auto --json </dev/null
        [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ] || { echo "$id: --auto answered an ask row" >&2; return 1; }
        run --separate-stderr lamboot-doctor-driver --yes </dev/null
        if [[ "$sev" == critical ]]; then
            [[ "$stderr" == *"typed confirmation required"* ]] || { echo "$id: no typed word asked" >&2; return 1; }
            [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
        else
            [ -s "$BATS_TEST_TMPDIR/lamboot-repair.log" ] || { echo "$id: the doctor ran nothing under --yes" >&2; return 1; }
        fi
        n=$((n + 1))
    done < <(rows ask)
    [ "$n" -ge 3 ]
}

@test "the capcheck row runs capcheck's own safe action" {
    local audit
    audit=$(jq -nc '{domains:[{name:"boot",checks:[{name:"boot.cmdline",status:"fail",human:"h",remediation:"r",actions:[{kind:"run_command",argv:["update-grub"],risk:"safe",idempotent:true}]}]}],quirks_matched:[]}')
    dc_stub lamboot-capcheck "echo '$audit'"
    dc_canned_diagnose '[]'
    run --separate-stderr env CAPCHECK_BIN_OVERRIDE="$DC_BIN/lamboot-capcheck" lamboot-doctor-driver --auto --json </dev/null
    [ -s "$BATS_TEST_TMPDIR/update-grub.log" ]
}

@test "a finding that asks for --reset-counter runs that and only that, never the whole repair plan" {
    local f
    f=$(dc_finding vm.lamboot_crash_counter error fail '["lamboot-repair","--reset-counter"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --yes --json </dev/null
    grep -qx '\[--reset-counter\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
    ! grep -q -- '--auto' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "the crash-loop state suggestion is lamboot-repair --reset-counter, which the repair registry has" {
    grep -q 'lamboot-repair --reset-counter' "$DC_REPO/tools/lamboot-diagnose"
    run env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-repair" --dump-registry
    printf '%s' "$output" | jq -e '[.subcommands[].args[]?.name] | any(startswith("--reset-counter"))' >/dev/null
}
