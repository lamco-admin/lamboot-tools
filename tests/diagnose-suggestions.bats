#!/usr/bin/env bats
# Every command lamboot-diagnose suggests exists today: each remediation argv it
# emits in a fixture run parses against the tools' own registries (a subcommand
# and flags the tool really has).

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    ARGV_FILE="$BATS_TEST_TMPDIR/argvs.jsonl"
    : > "$ARGV_FILE"
}

# collect LABEL: add every remediation argv of the last scan to the list.
collect() {
    printf '%s' "$output" | jq -c --arg fixture "$1" '.findings[] | select((.remediation.action // []) | type == "array" and length > 0) | {label:$fixture, id:.id, argv:.remediation.action}' >> "$ARGV_FILE"
}

scan_one() {
    local name="$1"; shift
    dc_prepare "$name"
    dc_run "$@"
    collect "$name $*"
}

# check_all: validate the list against the live registries.
check_all() {
    run python3 -I - "$DC_REPO" "$ARGV_FILE" <<'PY'
import importlib.util, json, os, shlex, sys
root, argv_file = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("gen_findings_index", os.path.join(root, "scripts/gen-findings-index.py"))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
regs = mod.dump_registries(root, None, os.path.join(root, "docs/handoff/registry"))
bad, seen = [], set()
for line in open(argv_file):
    rec = json.loads(line)
    cmd = " ".join(shlex.quote(a) for a in rec["argv"])
    seen.add(rec["id"])
    for problem in mod.validate_command(cmd, regs):
        bad.append("%s (%s): %s: %s" % (rec["id"], rec["label"], cmd, problem))
print("\n".join(bad))
print("ids checked: %s" % ", ".join(sorted(seen)), file=sys.stderr)
sys.exit(1 if bad else 0)
PY
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "every remediation argv in a scan of every fixture parses against the registries" {
    local d name
    for d in "$DC_FIXTURES"/diagnose-*; do
        name="${d##*/}"
        [[ "$name" == diagnose-common ]] && continue
        scan_one "$name"
    done
    [ "$(wc -l < "$ARGV_FILE")" -gt 3 ]
    check_all
}

@test "a critical ESP filesystem suggestion is a command that exists" {
    dc_prepare diagnose-fedora-201
    dc_stub findmnt "case \"\$*\" in *FSTYPE*) echo ext4 ;; *SOURCE*) echo /dev/sda1 ;; esac"
    dc_run --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.filesystem") | .severity == "critical" and (.remediation.action | length > 0)' >/dev/null
    collect esp.filesystem
    check_all
    ! echo "$output" | grep -q 'lamboot-esp recreate'
}

@test "a counter at the crash threshold suggests a command that exists" {
    dc_prepare diagnose-opensuse-130-btrfs
    dc_write_efivar "$BATS_TEST_TMPDIR/fx/efivars" LamBootState 1
    dc_write_efivar "$BATS_TEST_TMPDIR/fx/efivars" LamBootCrashCount 3
    dc_run --category vm
    echo "$output" | jq -e '.findings[] | select(.id == "vm.lamboot_crash_counter") | .remediation.action | length > 0' >/dev/null
    collect crash
    check_all
    ! echo "$output" | grep -q -- '--reset-counter'
}

@test "an ESP with filesystem errors suggests a command that exists" {
    dc_materialize diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs diagnose-fedora-201 "$BATS_TEST_TMPDIR/fx"
    dc_stub fsck.fat "exit 1"
    : > "$BATS_TEST_TMPDIR/disk.img"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
offline_setup() {
    LAMBOOT_OFFLINE_ACTIVE=1
    LAMBOOT_OFFLINE_LOOP_DEV=/dev/loop9
    LAMBOOT_OFFLINE_ESP='$BATS_TEST_TMPDIR/fx/esp'
    LAMBOOT_OFFLINE_ROOT='$BATS_TEST_TMPDIR/fx/root'
}
OVR
    dc_driver lamboot-diagnose "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img" --category esp
    echo "$output" | jq -e '.findings[] | select(.id == "esp.integrity") | .remediation.action | length > 0' >/dev/null
    collect integrity
    check_all
    ! echo "$output" | grep -q 'lamboot-esp repair'
}
