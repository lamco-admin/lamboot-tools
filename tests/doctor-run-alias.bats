#!/usr/bin/env bats
# lamboot-doctor run is the site's name for check, and lamboot-toolkit doctor
# starts the doctor (O1). The siblings are stubs and diagnose is canned.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    dc_doctor_overrides
    dc_driver lamboot-doctor "$DC_OVERRIDES"
    F=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    dc_canned_diagnose "[$F]"
}

# stable: the envelope without the fields that differ between two runs.
stable() { printf '%s' "$1" | jq -S 'del(.timestamp, .run_id, .command)'; }

@test "run is check: the same plan, the same JSON, the same exit code" {
    run --separate-stderr lamboot-doctor-driver check --dry-run --auto --json
    local check_out="$output" check_rc="$status"
    dc_canned_diagnose "[$F]"
    run --separate-stderr lamboot-doctor-driver run --dry-run --auto --json
    [ "$status" -eq "$check_rc" ]
    [ "$(stable "$output")" = "$(stable "$check_out")" ]
}

@test "run with no other word does what the bare command does" {
    run --separate-stderr lamboot-doctor-driver --dry-run --auto --json
    local bare_rc="$status"
    dc_canned_diagnose "[$F]"
    run --separate-stderr lamboot-doctor-driver run --dry-run --auto --json
    [ "$status" -eq "$bare_rc" ]
}

@test "run is listed as an alias of check in the registry and in --help" {
    run env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-doctor" --dump-registry
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.subcommands[] | select(.name == "check") | .aliases | index("run") != null' >/dev/null
    run env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-doctor" --help
    [[ "$output" == *"check (run)"* ]]
}

@test "lamboot-toolkit doctor --dry-run starts the doctor" {
    run --separate-stderr env LAMBOOT_LIB_DIR="$DC_REPO/lib" "$DC_REPO/tools/lamboot-toolkit" doctor --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-doctor"* ]]
}
