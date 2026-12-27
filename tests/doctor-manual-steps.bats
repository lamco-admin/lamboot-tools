#!/usr/bin/env bats
# lamboot-esp clean --apply and lamboot-nvram clean --apply ask for a word the
# user types, and the doctor never types it: such a step is shown as a manual
# step with the exact command. The siblings are stubs that record their
# arguments and what arrived on their standard input.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/junk"
    # The doctor requires its three siblings; a test that doesn't record one
    # still needs it to exist.
    dc_stub lamboot-repair "exit 0"
    dc_stub lamboot-esp "exit 0"
    dc_doctor_overrides
    cat >> "$DC_OVERRIDES" <<OVR
detect_esp() { printf '%s' '$ESP'; }
OVR
    dc_driver lamboot-doctor "$DC_OVERRIDES"
}

# worker_stub NAME: records its arguments and everything on its stdin, and
# exits 5 the way a worker does when its typed word is missing.
worker_stub() {
    dc_stub "$1" "if [ \"\$1 \$2\" = 'clean --json' ]; then cat '$BATS_TEST_TMPDIR/esp-files.json' 2>/dev/null || echo '{}'; exit 0; fi
{ printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/$1.log'
cat > '$BATS_TEST_TMPDIR/$1.stdin'
exit 5"
}

run_doctor() {
    local findings="[" first=1
    while [[ $# -gt 0 && "$1" != "--" ]]; do
        [[ $first -eq 1 ]] || findings+=","
        findings+="$1"; first=0; shift
    done
    findings+="]"
    shift
    dc_canned_diagnose "$findings"
    run --separate-stderr lamboot-doctor-driver "$@"
}

@test "an esp clean step is a manual step with the exact command, even under --auto --yes" {
    dc_recording_stub lamboot-repair
    worker_stub lamboot-esp
    local f
    f=$(dc_finding esp.free_space error fail '["lamboot-esp","clean","--apply"]' moderate)
    run_doctor "$f" -- --auto --yes </dev/null
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
    [[ "$stderr" == *"sudo lamboot-esp clean --apply"* ]]
    [ "$status" -eq 2 ]
    run_doctor "$f" -- --auto --yes --json </dev/null
    echo "$output" | jq -e '[.actions_taken[] | select(.finding_id == "esp.free_space" or .target == "esp.free_space")] | length >= 1' >/dev/null
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

@test "the manual step is listed under Manual steps in the human output" {
    worker_stub lamboot-esp
    local f
    f=$(dc_finding esp.free_space error fail '["lamboot-esp","clean","--apply"]' moderate)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --auto </dev/null
    [[ "$stderr" == *"Manual steps:"* ]]
    [[ "$stderr" == *"sudo lamboot-esp clean --apply"* ]]
    [[ "$stderr" != *"Applying: esp.free_space"* ]]
}

@test "a preview command in a finding is shown as it is, as a manual step" {
    worker_stub lamboot-esp
    local f
    f=$(dc_finding esp.free_space warning warn '["lamboot-esp","clean","--dry-run"]' safe)
    dc_canned_diagnose "[$f]"
    run --separate-stderr lamboot-doctor-driver --auto </dev/null
    [[ "$stderr" == *"sudo lamboot-esp clean --dry-run"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

@test "doctor clean --apply never puts a word on a worker's input and lists the commands to run" {
    worker_stub lamboot-nvram
    worker_stub lamboot-esp
    : > "$ESP/EFI/junk/a.bak"
    printf '%s\n' "$ESP/EFI/junk/a.bak" | jq -R . | jq -sc '{findings:[{id:"esp.clean.preview",context:{files:.}}]}' > "$BATS_TEST_TMPDIR/esp-files.json"
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver clean --apply --backup-dir '$BATS_TEST_TMPDIR/bk'"
    grep -q -- '\[--apply\]' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    grep -q -- '\[--apply\]' "$BATS_TEST_TMPDIR/lamboot-esp.log"
    [ ! -s "$BATS_TEST_TMPDIR/lamboot-nvram.stdin" ]
    [ ! -s "$BATS_TEST_TMPDIR/lamboot-esp.stdin" ]
    ! grep -q -- '--yes' "$BATS_TEST_TMPDIR/lamboot-esp.log"
    [[ "$stderr" == *"sudo lamboot-nvram clean --apply --backup-dir $BATS_TEST_TMPDIR/bk/nvram"* ]]
    [[ "$stderr" == *"sudo lamboot-esp clean --apply"* ]]
}

@test "doctor restore never puts a word on the nvram worker's input either" {
    worker_stub lamboot-nvram
    mkdir -p "$BATS_TEST_TMPDIR/bk/nvram"
    echo '{}' > "$BATS_TEST_TMPDIR/bk/MANIFEST.json"
    run --separate-stderr bash -c "printf 'clean\nrestore\nyes\n' | lamboot-doctor-driver restore --backup-dir '$BATS_TEST_TMPDIR/bk'"
    grep -q -- '\[restore\]\[--apply\]' "$BATS_TEST_TMPDIR/lamboot-nvram.log"
    [ ! -s "$BATS_TEST_TMPDIR/lamboot-nvram.stdin" ]
    [[ "$stderr" == *"sudo lamboot-nvram restore --apply --backup-dir $BATS_TEST_TMPDIR/bk/nvram"* ]]
}

@test "the doctor's source feeds no word to a worker" {
    ! grep -nE "\| *\"?\\\$(nv|esp)\"?|echo [a-z]+ *\| *\"?\\\$|<<< *['\"]?(clean|restore|yes)" "$BATS_TEST_DIRNAME/../tools/lamboot-doctor"
}

@test "no boot entries and a LamBoot that Secure Boot would refuse: enrolling is the step shown, not lamboot-repair" {
    dc_recording_stub lamboot-repair
    mkdir -p "$ESP/EFI/LamBoot" "$BATS_TEST_TMPDIR/efivars"
    : > "$ESP/EFI/LamBoot/lambootx64.efi"
    printf '\x06\x00\x00\x00\x01' > "$BATS_TEST_TMPDIR/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"
    dc_stub mokutil 'echo "MokListRT is empty"'
    local f
    f=$(dc_finding boot_entries.count error fail '["lamboot-repair"]' moderate)
    run_doctor "$f" -- --auto --yes </dev/null
    [[ "$stderr" == *"sudo mokutil --import $ESP/EFI/LamBoot/db.der"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-repair.log" ]
}

@test "under --offline the manual steps say not to run them on this machine" {
    local f
    f=$(dc_finding bls.entry_files warning warn '["lamboot-install","--update"]' moderate)
    : > "$BATS_TEST_TMPDIR/disk.img"
    run_doctor "$f" -- --offline "$BATS_TEST_TMPDIR/disk.img" --auto </dev/null
    [[ "$stderr" == *"on the system that boots from $BATS_TEST_TMPDIR/disk.img, not here"* ]]
}

# An offline repair has no fallback, fstab or fsck step, so no such command is given
# with --offline: there it answers that nothing is needed.
@test "under --offline a fallback or fstab step is one for the system itself" {
    local a b
    a=$(dc_finding esp.fallback_path warning warn '["lamboot-repair"]' moderate)
    b=$(dc_finding fstab.esp_uuid_form warning warn '["lamboot-repair","--fix-fstab"]' moderate)
    : > "$BATS_TEST_TMPDIR/disk.img"
    local c
    c=$(dc_finding esp.integrity warning warn '["lamboot-repair"]' moderate)
    run_doctor "$a, $b, $c" -- --offline "$BATS_TEST_TMPDIR/disk.img" --auto </dev/null
    [[ "$stderr" == *"sudo lamboot-repair --fix-fstab"* ]]
    [[ "$stderr" != *"lamboot-repair"*"--offline $BATS_TEST_TMPDIR"* ]]
}
