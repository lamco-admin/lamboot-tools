#!/usr/bin/env bats
# lamboot-esp deploy: the mount state is put back exactly as found on every way
# out (T1-28), two runs can't overlap (T1-27), and a backup of what will be
# overwritten exists before the first byte is written (T1-11, B5).

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    SRC="$BATS_TEST_TMPDIR/dist"
    rh_dist "$SRC"
    rh_esp_installed
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

@test "a read-only ESP is remounted read-write for the deploy and is read-only again afterwards" {
    rh_mount_esp "ro,relatime,fmask=0077,dmask=0077"
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    [ "$status" -eq 0 ]
    grep -q 'NEW-LAMBOOT-BINARY' "$RH_ESP/EFI/LamBoot/lambootx64.efi"
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
    [[ "$(cut -f4 "$RH_MNT")" == *fmask=0077* ]]
    [ "$(rh_calls '^mount .*remount,rw' | wc -l)" -eq 1 ]
    [ "$(rh_calls '^mount .*remount,ro' | wc -l)" -eq 1 ]
}

@test "a read-write ESP is never remounted read-only (the reverse of the same bug)" {
    rh_mount_esp "rw,relatime,fmask=0077,dmask=0077"
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    [ "$status" -eq 0 ]
    [[ "$(cut -f4 "$RH_MNT")" == rw,* ]]
    [ -z "$(rh_calls '^mount')" ]
}

@test "a failed deploy still puts a read-only ESP back to read-only" {
    rh_mount_esp "ro,relatime"
    rh_stub_cp 'case "$*" in *lamboot-esp-deploy*) echo "cp: stub write failure" >&2; exit 1 ;; esac'
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    [ "$status" -ne 0 ]
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
    [ "$(rh_calls '^mount .*remount,ro' | wc -l)" -eq 1 ]
}

@test "SIGTERM in the middle of a deploy puts a read-only ESP back to read-only" {
    rh_mount_esp "ro,relatime"
    # The copy waits to be released, so the signal lands in the middle of the
    # deploy however slowly the machine gets there. Both waits end by themselves.
    export HELD="$BATS_TEST_TMPDIR/copying" RELEASE="$BATS_TEST_TMPDIR/release"
    rh_stub_cp 'case "$*" in *lamboot-esp-deploy*) : > "$HELD"; for _ in $(seq 1 1200); do [ -e "$RELEASE" ] && break; sleep 0.1; done ;; esac'
    bash "$RH_ASROOT" "$RH_ESPTOOL" deploy --esp "$RH_ESP" --src "$SRC" --yes >/dev/null 2>&1 &
    pid=$!
    for _ in $(seq 1 600); do
        [[ -e "$HELD" ]] && break
        sleep 0.1
    done
    [[ -e "$HELD" ]]
    [[ "$(cut -f4 "$RH_MNT")" == rw,* ]]
    kill -TERM "$pid"
    : > "$RELEASE"
    wait "$pid" || true
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
}

@test "a deploy that can't remount read-write exits 2 and says so, with nothing written" {
    rh_mount_esp "ro,relatime"
    export STUB_REMOUNT_FAIL=1
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    [ "$status" -eq 2 ]
    [[ "$output" == *"Could not remount ESP read-write"* ]]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "deploy refuses with exit 8 while another run holds the lock, and touches nothing" {
    lbt_need flock
    ( exec 9>>"$LAMBOOT_LOCK_FILE"; flock -n 9 && sleep 4 ) &
    holder=$!
    sleep 0.5
    rh_mount_esp "ro,relatime"
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    kill "$holder" 2>/dev/null || true; wait "$holder" 2>/dev/null || true
    [ "$status" -eq 8 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ -z "$(rh_calls '^mount')" ]
}

@test "deploy backs up the files it will overwrite before it writes, and names the backup" {
    lbt_need jq
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -d "$dir" ]
    [ -f "$dir/SUCCESS.flag" ]
    grep -q 'REAL-LAMBOOT-BINARY-v1' "$dir/files$RH_ESP/EFI/LamBoot/lambootx64.efi"
    grep -q 'real = true' "$dir/files$RH_ESP/EFI/LamBoot/policy.toml.new" 2>/dev/null \
        || [ ! -e "$dir/files$RH_ESP/EFI/LamBoot/policy.toml.new" ]
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.backup_ref == null)] | length == 0' >/dev/null
}

@test "a backup that can't be made stops the deploy with exit 4 before anything is written" {
    chmod 0500 "$LAMBOOT_BACKUP_ROOT"
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes
    chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "--backup-dir puts the deploy's backup in that directory" {
    mkdir -m 0700 "$BATS_TEST_TMPDIR/mybackups"
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes --backup-dir "$BATS_TEST_TMPDIR/mybackups" --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [[ "$dir" == "$BATS_TEST_TMPDIR/mybackups/"* ]]
}
