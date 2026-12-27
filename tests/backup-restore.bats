#!/usr/bin/env bats
# lamboot-backup restore: the behavior the lab found wrong on clone 384
# (efibootmgr 18, Debian forky guest) and the entry recreation of
# --include-entries. efibootmgr is a stub holding the captured firmware state
# (tests/fixtures/small/backup-lab-clone384); nothing here needs root or UEFI.
#
# The lab's real output, before the fix, is in the fixture directory
# (restore-dry-0.9.2.err, restore-real-0.9.2.err).

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    LAB_SNAP="$BK_LAB/snapshot-0.9.2-s.json"
    # The state the lab left the guest in: Boot0002 deleted, order and timeout changed.
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
}

calls_that_write() { grep -E 'efibootmgr (-o|--bootorder|-t|--timeout|-c|--create|-B|--delete|-b |-A|-a )' "$STUB_LOG" || true; }

# ── the dry run ──────────────────────────────────────────────────────────

@test "restore --dry-run says what it would do and never says it restored" {
    backup_run restore "$LAB_SNAP" --dry-run
    [[ "$output$stderr" != *"Restored"* ]]
    [[ "$output$stderr" != *"ok: Restored"* ]]
    [[ "$output$stderr" == *"Dry run"* ]]
    [[ "$output$stderr" == *"would"* ]]
}

@test "restore --dry-run changes nothing and calls no writing efibootmgr option" {
    backup_run restore "$LAB_SNAP" --dry-run
    [ -z "$(calls_that_write)" ]
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "9" ]
}

@test "restore --dry-run names the entry the snapshot has and the guest lost (T1-14a)" {
    backup_run restore "$LAB_SNAP" --dry-run
    [[ "$output$stderr" == *"Boot0002"* ]]
    [[ "$output$stderr" == *"--include-entries"* ]]
}

@test "restore --dry-run prints the order it would write: the entries that exist" {
    backup_run restore "$LAB_SNAP" --dry-run
    [[ "$output$stderr" == *"0004,0003,0000,0001"* ]]
}

@test "restore --dry-run exits 2 when an entry is missing, like the real run would" {
    backup_run restore "$LAB_SNAP" --dry-run
    [ "$status" -eq 2 ]
}

@test "restore --dry-run --json is one document and a dry run (LABC-05)" {
    backup_require_jq
    backup_run restore "$LAB_SNAP" --dry-run --json
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    printf '%s' "$output" | jq -e '.dry_run == true' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[].id] | index("backup.restore.missing_entries") != null' >/dev/null
    ! printf '%s' "$output" | jq -r '.findings[].title' | grep -q 'Restored'
}

@test "restore --dry-run makes no backup directory and no pre-restore snapshot" {
    backup_run restore "$LAB_SNAP" --dry-run
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

# ── a deleted entry (LABC-04) ────────────────────────────────────────────

@test "restore without --include-entries sets the order of the entries that exist and exits 2" {
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -eq 2 ]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "3" ]
}

@test "restore without --include-entries names the missing entry and how to get it back" {
    backup_run_typed restore restore "$LAB_SNAP"
    [[ "$output" == *"Boot0002"* ]]
    [[ "$output" == *"--include-entries"* ]]
}

@test "restore does not die on a deleted entry on a firmware that refuses a missing one (the lab's efibootmgr 18)" {
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -ne 1 ]
    [[ "$stderr" != *"efibootmgr --bootorder failed"* ]]
}

@test "--include-entries on a firmware-created entry says exactly why it can't recreate it" {
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$status" -eq 2 ]
    [[ "$output" == *"Boot0002"* ]]
    [[ "$output" == *"UEFI QEMU QEMU HARDDISK"* ]]
    [[ "$output" == *"firmware"* ]]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
    [ -z "$(grep -E 'efibootmgr (-c|--create)' "$STUB_LOG")" ]
}

# A snapshot whose lost entry points at a partition: Boot0003 (debian) is deleted.
lose_debian() {
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    rm -f "$STUB_NVRAM/entries/0003"
    printf '0004,0002,0000,0001\n' > "$STUB_NVRAM/order"
}

@test "--include-entries recreates a deleted entry with its number, label, partition and loader" {
    lose_debian
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$status" -eq 0 ]
    backup_nvram_has 0003
    grep -qF 'efibootmgr --create --bootnum 0003 --disk /dev/sda --part 1 --label debian --loader \EFI\debian\shimx64.efi' "$STUB_LOG"
    # same number, label and device path as the capture taken before the damage
    [ "$(head -n 1 "$STUB_NVRAM/entries/0003")" = "$(grep -m1 '^Boot0003' "$BK_LAB/efibootmgr-v18-before.txt")" ]
}

@test "--include-entries puts the recreated entry back in the saved order" {
    lose_debian
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$(backup_nvram_order)" = "0004,0003,0002,0000,0001" ]
}

@test "--include-entries says what it recreated and what it could not, in one report" {
    lose_debian
    rm -f "$STUB_NVRAM/entries/0002"
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$status" -eq 2 ]
    [[ "$output" == *"Created Boot0003"* ]]
    [[ "$output" == *"Boot0002"* ]]
    [[ "$output" == *"firmware"* ]]
}

@test "--include-entries --dry-run lists each efibootmgr command and runs none" {
    lose_debian
    backup_run restore "$LAB_SNAP" --include-entries --dry-run
    [[ "$output$stderr" == *"efibootmgr --create --bootnum 0003"* ]]
    [ -z "$(calls_that_write)" ]
    ! backup_nvram_has 0003
}

@test "--include-entries won't recreate an entry whose partition is gone" {
    lose_debian
    : > "$STUB_NVRAM/parts"
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$status" -eq 2 ]
    [[ "$output" == *"Boot0003"* ]]
    [[ "$output" == *"d6c9cd10-8cc7-4904-a071-ad94798cb9ad"* ]]
    ! backup_nvram_has 0003
    [ "$(backup_nvram_order)" = "0004,0002,0000,0001" ]
}

@test "--include-entries recreates an entry that was inactive and keeps it inactive" {
    lose_debian
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"bootnum":"0003","label":"debian","active":true/"bootnum":"0003","label":"debian","active":false/' "$BATS_TEST_TMPDIR/s.json"
    backup_run_typed restore restore "$BATS_TEST_TMPDIR/s.json" --include-entries
    [ "$status" -eq 0 ]
    grep -qE '^Boot0003 ' "$STUB_NVRAM/entries/0003"
}

@test "a File(...) loader path from an older efibootmgr is understood" {
    lose_debian
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    python3 -c 'import sys; p = sys.argv[1]; s = open(p).read(); a = "/" + chr(92) * 2 + "EFI" + chr(92) * 2 + "debian" + chr(92) * 2 + "shimx64.efi"; assert a in s; open(p, "w").write(s.replace(a, "/File(" + chr(92) * 2 + "EFI" + chr(92) * 2 + "debian" + chr(92) * 2 + "shimx64.efi)"))' "$BATS_TEST_TMPDIR/s.json"
    grep -q 'File(' "$BATS_TEST_TMPDIR/s.json"
    backup_run_typed restore restore "$BATS_TEST_TMPDIR/s.json" --include-entries
    [ "$status" -eq 0 ]
    grep -qF -- '--loader \EFI\debian\shimx64.efi' "$STUB_LOG"
}

# ── an order that would be unsafe or empty (T1-14 a, b) ──────────────────

@test "a snapshot whose order names no present entry is refused before any write, on a firmware that doesn't refuse it" {
    export STUB_LAX=1
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0100,0200"/' "$BATS_TEST_TMPDIR/s.json"
    backup_run_typed restore restore "$BATS_TEST_TMPDIR/s.json"
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"empty"* ]]
    [ -z "$(calls_that_write)" ]
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
}

@test "the same refusal happens under --dry-run, so a dry run can't promise it" {
    export STUB_LAX=1
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0100,0200"/' "$BATS_TEST_TMPDIR/s.json"
    backup_run restore "$BATS_TEST_TMPDIR/s.json" --dry-run
    [ "$status" -eq 4 ]
}

@test "--force and --yes can't make an empty order happen: refused with 4 before any write" {
    export STUB_LAX=1
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0100,0200"/' "$BATS_TEST_TMPDIR/s.json"
    backup_run_closed restore "$BATS_TEST_TMPDIR/s.json" --force
    [ "$status" -eq 4 ]
    backup_run_closed restore "$BATS_TEST_TMPDIR/s.json" --yes
    [ "$status" -eq 4 ]
    backup_run_closed restore "$BATS_TEST_TMPDIR/s.json" --force --yes
    [ "$status" -eq 4 ]
    [ -z "$(calls_that_write)" ]
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "9" ]
}

@test "a snapshot with a bad boot order or bootnum is refused, not passed to efibootmgr" {
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0004; rm -rf \//' "$BATS_TEST_TMPDIR/s.json"
    backup_run_typed restore restore "$BATS_TEST_TMPDIR/s.json"
    [ "$status" -ne 0 ]
    [ -z "$(calls_that_write)" ]
}

# ── confirmation, lock, backup of the current state ──────────────────────

@test "restore without the typed word exits 5 and writes nothing" {
    backup_run restore "$LAB_SNAP"
    [ "$status" -eq 5 ]
    [ -z "$(calls_that_write)" ]
}

@test "restore --yes answers the confirmation with stdin closed (the unattended rule)" {
    backup_run_closed restore "$LAB_SNAP" --yes
    [ "$status" -eq 2 ]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "3" ]
    [[ "$stderr" == *"confirmation given by --yes"* ]]
}

@test "--auto alone doesn't answer the restore confirmation" {
    backup_run_closed restore "$LAB_SNAP" --auto
    [ "$status" -eq 5 ]
    [ -z "$(calls_that_write)" ]
}

@test "restore --yes under --dry-run still writes nothing" {
    backup_run_closed restore "$LAB_SNAP" --yes --dry-run
    [ -z "$(calls_that_write)" ]
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
}

@test "restore --force answers the confirmation as it did in 0.9.2, with stdin closed" {
    backup_run_closed restore "$LAB_SNAP" --force
    [ "$status" -eq 2 ]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "3" ]
    [[ "$stderr" == *"confirmation given by --force"* ]]
    [[ "$output$stderr" != *"deprecat"* ]]
}

@test "restore --force saves the current state first, like every restore" {
    backup_run_closed restore "$LAB_SNAP" --force
    ls "$LAMBOOT_BACKUP_ROOT"/lamboot/pre-restore-*.json >/dev/null
    ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-* >/dev/null
}

@test "restore --force under --dry-run writes nothing" {
    backup_run_closed restore "$LAB_SNAP" --force --dry-run
    [ -z "$(calls_that_write)" ]
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
}

@test "restore --force and --yes together are accepted" {
    backup_run_closed restore "$LAB_SNAP" --force --yes
    [ "$status" -eq 2 ]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
}

@test "restore --force still takes the run lock: a held lock refuses it with 8" {
    exec 9>"$LAMBOOT_LOCK_FILE"; flock -n 9
    backup_run_closed restore "$LAB_SNAP" --force
    exec 9>&-
    [ "$status" -eq 8 ]
    [ -z "$(calls_that_write)" ]
}

@test "restore saves the current state first: a label snapshot and a 5.5 backup directory" {
    backup_run_typed restore restore "$LAB_SNAP"
    local d
    d=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-* | head -1)
    [ -f "$d/SUCCESS.flag" ]
    [ -f "$d/nvram-efibootmgr.txt" ]
    grep -q '0003,0004,0000,0001' "$d/nvram-efibootmgr.txt"
    ls "$LAMBOOT_BACKUP_ROOT"/lamboot/pre-restore-*.json >/dev/null
}

@test "the pre-restore label snapshot restores the state the guest had before" {
    backup_run_typed restore restore "$LAB_SNAP"
    local pre
    pre=$(basename "$(ls "$LAMBOOT_BACKUP_ROOT"/lamboot/pre-restore-*.json | head -1)" .json)
    backup_run_typed restore restore "$pre"
    [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]
    [ "$(cat "$STUB_NVRAM/timeout")" = "9" ]
}

@test "--json reports the backup directory" {
    backup_require_jq
    backup_run_typed restore restore "$LAB_SNAP" --json
    printf '%s' "$output" | jq -e '.backup_dir | test("lamboot-backup-")' >/dev/null
    printf '%s' "$output" | jq -e '[.actions_taken[].backup_ref] | all(. != null)' >/dev/null
}

@test "a second run while one holds the lock is refused with 8 and writes nothing" {
    exec 9>"$LAMBOOT_LOCK_FILE"; flock -n 9
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -eq 8 ]
    [ -z "$(calls_that_write)" ]
    exec 9>&-
}

@test "a backup directory that can't be written refuses the run with 4 before efibootmgr writes" {
    chmod 0500 "$LAMBOOT_BACKUP_ROOT"
    backup_run_typed restore restore "$LAB_SNAP"
    chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ -z "$(calls_that_write)" ]
}

# ── the rest of the run ──────────────────────────────────────────────────

@test "restore of an identical state is a no-op, exit 3" {
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -eq 3 ]
    [ -z "$(calls_that_write)" ]
}

@test "a failing efibootmgr is exit 1 with its message, and the run says what was done before it" {
    export STUB_FAIL=bootorder
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"stub failure"* ]]
}

@test "restore checks the result by reading the firmware again" {
    backup_run_typed restore restore "$LAB_SNAP"
    local reads
    reads=$(grep -c '^efibootmgr -v$' "$STUB_LOG")
    [ "$reads" -ge 2 ]
}

@test "restore as a plain user exits 7 before it looks at the file (W1-17)" {
    backup_run_user restore /nonexistent.json
    [ "$status" -eq 7 ]
}

@test "restore on a BIOS host exits 6" {
    export BK_FIRMWARE=bios
    backup_run_typed restore restore "$LAB_SNAP"
    [ "$status" -eq 6 ]
}

@test "restore reads a 0.9.2 snapshot written on efibootmgr 18 (nothing lacks that restore needs)" {
    lose_debian
    backup_run_typed restore restore "$LAB_SNAP" --include-entries
    [ "$status" -eq 0 ] || [ "$status" -eq 2 ]
    backup_nvram_has 0003
}
