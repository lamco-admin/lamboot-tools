#!/usr/bin/env bats
# --doctor-resume (decision row 21): the root side treats the plan the
# unprivileged scan saved as a preview only. It re-diagnoses with fresh
# evidence, says whether the plan matches, and refuses a saved plan with a
# traversal in its id, another owner, or write access for others. Nothing here
# runs sudo; the saved plan's directory and the invoking user are test hooks.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

RID=2026-01-01T00-00-00-abcdef

setup() {
    lbt_need jq
    lbt_need python3
    [ "$(id -u)" -ne 0 ] || skip "the escalation path only runs for a normal user"
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    dc_recording_stub lamboot-repair
    dc_recording_stub lamboot-esp
    dc_stub sudo "{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/sudo.log'; exit 0"
    F1=$(dc_finding fstab.esp_entry error fail '["lamboot-repair","--fix-fstab"]' moderate)
    F2=$(dc_finding boot_entries.count error fail '["lamboot-repair"]' moderate)
    PREVIEW_DIR="$BATS_TEST_TMPDIR/xdg/lamboot-doctor"
}

# root_side: the overrides for the resumed, root-side run of the test.
root_side() {
    DC_OVERRIDES="$BATS_TEST_TMPDIR/root-side.sh"
    cat > "$DC_OVERRIDES" <<OVR
maybe_escalate() { :; }
require_root() { :; }
acquire_run_lock() { :; }
_preview_dir() { printf '%s' '$PREVIEW_DIR'; }
${1:-}
OVR
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

# save_preview FINDING...: the plan an unprivileged run would have saved.
save_preview() {
    local findings="[" first=1 f
    for f in "$@"; do [[ $first -eq 1 ]] || findings+=","; findings+="$f"; first=0; done
    dc_canned_diagnose "$findings]"
    : > "$BATS_TEST_TMPDIR/none.sh"
    dc_driver lamboot-doctor "$BATS_TEST_TMPDIR/none.sh"
    run --separate-stderr lamboot-doctor-driver --auto --json
    PREVIEW_FILE=$(ls "$PREVIEW_DIR"/*.plan | head -n 1)
    RUN_ID="$(basename "$PREVIEW_FILE" .plan)"
}

@test "the unprivileged side saves its plan privately in the caller's runtime directory and resumes by id" {
    save_preview "$F1"
    [ "$(stat -c %a "$PREVIEW_DIR")" = 700 ]
    [ "$(stat -c %a "$PREVIEW_FILE")" = 600 ]
    [ "$(stat -c %u "$PREVIEW_FILE")" = "$(id -u)" ]
    grep -q 'fstab.esp_entry' "$PREVIEW_FILE"
    grep -q "\[--doctor-resume\]\[$RUN_ID\]" "$BATS_TEST_TMPDIR/sudo.log"
    ! grep -q '/var/lib/lamboot-doctor' "$BATS_TEST_TMPDIR/sudo.log"
}

@test "a matching preview is said to match, and the plan runs from a fresh scan" {
    save_preview "$F1"
    root_side
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [[ "$stderr" == *"matches the preview"* ]]
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
    echo "$output" | jq -e '[.findings[].id] | index("doctor.resume.preview_matches") != null' >/dev/null
    [ -e "$BATS_TEST_TMPDIR/diagnose-args.log" ]
}

@test "the root side scans again, whatever the saved plan says" {
    save_preview "$F1" "$F2"
    rm -f "$BATS_TEST_TMPDIR/diagnose-args.log"
    root_side
    dc_canned_diagnose '[]'
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ -e "$BATS_TEST_TMPDIR/diagnose-args.log" ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "a plan that differs prints the difference and, under --yes or --auto, applies nothing" {
    save_preview "$F1"
    root_side
    dc_canned_diagnose "[$F1,$F2]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 5 ]
    [[ "$stderr" == *"differs from the preview"* ]]
    [[ "$stderr" == *"+ boot_entries.count"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    dc_canned_diagnose "[$F1,$F2]"
    run --separate-stderr lamboot-doctor-driver --yes --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 5 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "steps only root sees that are shown and never run don't stop an unattended run" {
    local w
    w=$(dc_finding capcheck.domain.secure-boot.sbat-in-efi-binaries warning fail '["apt-get","install","shim-signed"]' moderate)
    save_preview "$F1" "$F2"
    root_side
    dc_canned_diagnose "[$F1,$w]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [[ "$stderr" == *"differs from the preview"* ]]
    [[ "$stderr" != *"nothing was applied"* ]]
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a plan that lost a step shows it as removed" {
    save_preview "$F1" "$F2"
    root_side
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --dry-run --doctor-resume "$RUN_ID"
    [[ "$stderr" == *"- boot_entries.count"* ]]
}

@test "an interactive resume with a different plan shows the difference and then asks" {
    save_preview "$F1"
    root_side
    dc_canned_diagnose "[$F1,$F2]"
    run --separate-stderr bash -c "printf 'no\n' | lamboot-doctor-driver --doctor-resume '$RUN_ID'"
    [[ "$stderr" == *"differs from the preview"* ]]
    [[ "$stderr" == *"Continue with plan"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "no saved plan is said and the run goes on from the fresh scan" {
    root_side
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RID" --json
    [[ "$stderr" == *"No saved plan"* ]]
    grep -qx '\[--fix-fstab\]\[--auto\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-repair.log"
}

@test "a saved plan owned by another user is refused, never read, and an unattended run stops" {
    save_preview "$F1"
    root_side "_preview_expected_uid() { printf 0; }"
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"refused"* && "$stderr" == *"owned by"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
    echo "$output" | jq -e '[.findings[].id] | index("doctor.resume.preview_refused") != null' >/dev/null
}

@test "a saved plan others can write is refused, group and world alike" {
    save_preview "$F1"
    root_side
    local mode
    for mode in 666 620 602 660; do
        chmod "$mode" "$PREVIEW_FILE"
        dc_canned_diagnose "[$F1]"
        run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
        [ "$status" -eq 4 ] || { echo "mode $mode: exit $status" >&2; return 1; }
        [[ "$stderr" == *"can be written by others"* ]]
    done
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "a saved plan in a directory others can write is refused" {
    save_preview "$F1"
    root_side
    chmod 777 "$PREVIEW_DIR"
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 4 ]
    chmod 700 "$PREVIEW_DIR"
}

@test "a symlink, an oversize file and a file that isn't a plan are refused" {
    save_preview "$F1"
    root_side
    local good="$PREVIEW_FILE.good"
    cp "$PREVIEW_FILE" "$good"; chmod 600 "$good"
    rm -f "$PREVIEW_FILE"; ln -s "$good" "$PREVIEW_FILE"
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 4 ]; [[ "$stderr" == *"symlink"* ]]
    rm -f "$PREVIEW_FILE"; { cat "$good"; head -c 70000 /dev/zero | tr '\0' 'x'; } > "$PREVIEW_FILE"; chmod 600 "$PREVIEW_FILE"
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 4 ]; [[ "$stderr" == *"larger than"* ]]
    printf 'not a plan\n' > "$PREVIEW_FILE"
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ "$status" -eq 4 ]; [[ "$stderr" == *"isn't a plan preview"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "an id with a traversal in it is refused and the file it names is never read" {
    mkdir -p "$BATS_TEST_TMPDIR/xdg"
    printf 'lamboot-doctor-preview 1\nPWNED\tcritical\tauto\tx\n' > "$BATS_TEST_TMPDIR/xdg/x.plan"; chmod 600 "$BATS_TEST_TMPDIR/xdg/x.plan"
    root_side
    dc_canned_diagnose "[$F1]"
    local bad
    for bad in '../x' '../../xdg/x' "$RID/../../x" '/etc/passwd'; do
        run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$bad" --json
        [ "$status" -eq 1 ] || { echo "accepted '$bad'" >&2; return 1; }
        [[ "$output$stderr" != *PWNED* ]]
    done
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "the saved plan is removed after the run, and kept with --keep-resume-state" {
    save_preview "$F1"
    root_side
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --keep-resume-state --json
    [ -e "$PREVIEW_FILE" ]
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RUN_ID" --json
    [ ! -e "$PREVIEW_FILE" ]
}

@test "the old root-only cache directory is gone" {
    ! grep -q 'var/lib/lamboot-doctor' "$DC_REPO/tools/lamboot-doctor"
}

@test "--json stays one document when the repair that runs prints its own report" {
    dc_stub lamboot-repair 'echo "repair: Verification: 4 checks passed"; exit 0'
    root_side
    dc_canned_diagnose "[$F1]"
    run --separate-stderr lamboot-doctor-driver --auto --doctor-resume "$RID" --json
    jq -es 'length == 1' <<< "$output" >/dev/null
    [[ "$stderr" == *"4 checks passed"* ]]
}
