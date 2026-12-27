#!/usr/bin/env bats
# lamboot-doctor clean and restore write only inside the ESP and ask first (T2-17).
# The ESP is a scratch directory; lamboot-esp and lamboot-nvram are stubs.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    lbt_need python3
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/junk"
    dc_recording_stub lamboot-nvram
    dc_stub lamboot-esp "if [ \"\$1 \$2\" = 'clean --json' ]; then cat '$BATS_TEST_TMPDIR/esp-files.json'; else { printf '[%s]' \"\$@\"; printf '\\n'; } >> '$BATS_TEST_TMPDIR/lamboot-esp.log'; fi; exit 0"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
require_root() { :; }
acquire_run_lock() { :; }
detect_esp() { printf '%s' '$ESP'; }
OVR
    dc_driver lamboot-doctor "$BATS_TEST_TMPDIR/overrides.sh"
}

# esp_files PATH...: what the lamboot-esp stub's clean --json reports.
esp_files() {
    printf '%s\n' "$@" | jq -R . | jq -sc '{findings:[{id:"esp.clean.preview",context:{files:.}}]}' > "$BATS_TEST_TMPDIR/esp-files.json"
}

@test "a file name with a newline stays one path and nothing outside the ESP is backed up" {
    : > "$ESP/EFI/junk/a.bak"
    mkdir -p "$BATS_TEST_TMPDIR/outside"; echo secret > "$BATS_TEST_TMPDIR/outside/b"
    esp_files "$ESP/EFI/junk/a.bak" "$ESP/EFI/junk/x
$BATS_TEST_TMPDIR/outside/b"
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver clean --apply --only esp --backup-dir '$BATS_TEST_TMPDIR/bk'"
    [ "$status" -eq 0 ]
    [ -e "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk/a.bak" ]
    [ ! -e "$BATS_TEST_TMPDIR/bk/esp$BATS_TEST_TMPDIR/outside/b" ]
}

@test "the backup directory is private" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    run --separate-stderr bash -c "printf 'yes\n' | lamboot-doctor-driver clean --apply --only esp --backup-dir '$BATS_TEST_TMPDIR/bk'"
    [ "$(stat -c %a "$BATS_TEST_TMPDIR/bk")" = "700" ]
}

@test "clean --apply --yes answers the question (as in 0.9.2) and passes the answer to the worker" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --only esp --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 0 ]
    grep -q -- '\[clean\]\[--apply\]\[--yes\]' "$BATS_TEST_TMPDIR/lamboot-esp.log"
    [ -e "$BATS_TEST_TMPDIR/bk" ]
}

@test "clean --apply with no --yes and nothing typed isn't answered, and removes nothing" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --only esp --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 5 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
    [ ! -e "$BATS_TEST_TMPDIR/bk" ]
}

@test "restore writes only inside the ESP" {
    mkdir -p "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk" "$BATS_TEST_TMPDIR/bk/esp$BATS_TEST_TMPDIR/outside"
    echo in > "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk/a.bak"
    echo out > "$BATS_TEST_TMPDIR/bk/esp$BATS_TEST_TMPDIR/outside/b"
    echo '{}' > "$BATS_TEST_TMPDIR/bk/MANIFEST.json"
    run --separate-stderr lamboot-doctor-driver restore --only esp --backup-dir "$BATS_TEST_TMPDIR/bk"
    [ "$status" -eq 0 ]
    [ "$(cat "$ESP/EFI/junk/a.bak")" = in ]
    [ ! -e "$BATS_TEST_TMPDIR/outside/b" ]
}

@test "restore refuses when the ESP isn't mounted, instead of writing into the root filesystem" {
    mkdir -p "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk"
    echo in > "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk/a.bak"
    echo '{}' > "$BATS_TEST_TMPDIR/bk/MANIFEST.json"
    printf 'detect_esp() { return 1; }\n' >> "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr lamboot-doctor-driver restore --only esp --backup-dir "$BATS_TEST_TMPDIR/bk"
    [ "$status" -eq 7 ]
    [ ! -e "$ESP/EFI/junk/a.bak" ]
}

@test "a file whose backup copy failed stays on the ESP, and the run isn't called complete" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    # cp fails for real: a directory stands where the copy would go.
    mkdir -p "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk/a.bak/a.bak"
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --only esp --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 2 ]
    [ ! -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
    [[ "$stderr" != *"Clean complete"* ]]
}

@test "a worker that fails makes clean and restore end incomplete" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    dc_stub lamboot-esp "if [ \"\$1 \$2\" = 'clean --json' ]; then cat '$BATS_TEST_TMPDIR/esp-files.json'; exit 0; fi; exit 1"
    dc_stub lamboot-nvram "exit 1"
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 2 ]
    [[ "$stderr" != *"Clean complete"* ]]
    mkdir -p "$BATS_TEST_TMPDIR/bk/nvram"
    run --separate-stderr bash -c "lamboot-doctor-driver restore --yes --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 2 ]
    [[ "$stderr" != *"Restore complete"* ]]
}

# cp_that_cant_keep_owner: GNU cp -a onto FAT writes the file, says it failed
# to preserve ownership and exits 1.
cp_that_cant_keep_owner() {
    dc_stub cp "$(command -v cp) \"\$@\" || exit 1; echo \"cp: failed to preserve ownership for '\${!#}': Operation not permitted\" >&2; exit 1"
}

@test "a file restored whole isn't a failed step when cp couldn't keep its owner" {
    mkdir -p "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk"
    echo in > "$BATS_TEST_TMPDIR/bk/esp$ESP/EFI/junk/a.bak"
    echo '{}' > "$BATS_TEST_TMPDIR/bk/MANIFEST.json"
    cp_that_cant_keep_owner
    run --separate-stderr lamboot-doctor-driver restore --only esp --backup-dir "$BATS_TEST_TMPDIR/bk"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"restored 1 file"* ]]
}

@test "a whole backup copy isn't a failed one when cp couldn't keep its owner" {
    echo x > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    cp_that_cant_keep_owner
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --only esp --backup-dir '$BATS_TEST_TMPDIR/bk' <&-"
    [ "$status" -eq 0 ]
    [ -e "$BATS_TEST_TMPDIR/lamboot-esp.log" ]
}

@test "the preview names each file, and an ESP with nothing stale isn't a failed step" {
    : > "$ESP/EFI/junk/a.bak"
    esp_files "$ESP/EFI/junk/a.bak"
    run --separate-stderr lamboot-doctor-driver clean --only esp
    [[ "$stderr" == *"    $ESP/EFI/junk/a.bak"* ]]
    # lamboot-esp clean exits 3 when it finds nothing.
    dc_stub lamboot-esp "echo '{\"findings\":[]}'; exit 3"
    run --separate-stderr bash -c "lamboot-doctor-driver clean --apply --yes --only esp --backup-dir '$BATS_TEST_TMPDIR/bk2' <&-"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"no stale files"* && "$stderr" != *"didn't list"* ]]
}
