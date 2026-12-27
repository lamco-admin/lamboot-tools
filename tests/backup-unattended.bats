#!/usr/bin/env bats
# The documented unattended forms of lamboot-backup, each run with nothing on
# stdin (a cron job, a systemd unit, a script with no terminal). The rule these
# pin: a documented unattended form of a released command keeps working.
#
# Released 0.9.2 documented "restore FILE --force" (registry and SPEC), took
# --yes from the CLI contract, and had "save FILE --force" overwrite. This
# release adds delete and the ESP restores, which take --yes. --auto alone and
# --force on delete are NOT answers, and no flag lets an empty boot order or a
# missing root through. Each @test names the form it pins.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    backup_require_jq
    LAB_SNAP="$BK_LAB/snapshot-0.9.2-s.json"
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/BOOT" "$ESP/EFI/LamBoot"
    head -c 20000 /dev/zero | tr '\0' 'S' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    printf 'timeout = 3\n' > "$ESP/EFI/LamBoot/policy.toml"
    export LAMBOOT_AGE_BIN=/nonexistent/age LAMBOOT_GPG_BIN=/nonexistent/gpg
}

writes() { grep -E 'efibootmgr (-o|--bootorder|-t|--timeout|-c|--create|-B|--delete|-b |-A|-a )' "$STUB_LOG" || true; }
tree_sums() { ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ); }
damaged_order() { [ "$(backup_nvram_order)" = "0003,0004,0000,0001" ]; }
restored_order() { [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]; }

# backup_run_shut ARGS...: the tool as root with descriptor 0 closed INSIDE the
# quoted command. (Closing it on `run` itself hands descriptor 0 to run's own
# capture pipe, and a prompt would then wait forever.) A form that is truly
# unattended never reads it.
backup_run_shut() {
    run --separate-stderr bash -c 'bash "$1" "$2" "${@:3}" <&-' _ "$BK_HARNESS/as-root.sh" "$BK_TOOL" "$@"
}

# ── restore of the NVRAM (0.9.2: "restore FILE --force", --yes) ───────────

@test "unattended: restore FILE --force (0.9.2's documented skip) restores and exits 2 for the firmware's own entry" {
    backup_run_closed restore "$LAB_SNAP" --force
    [ "$status" -eq 2 ]
    restored_order
}

@test "unattended: restore FILE --yes restores and exits 2 for the firmware's own entry" {
    backup_run_closed restore "$LAB_SNAP" --yes
    [ "$status" -eq 2 ]
    restored_order
}

@test "unattended: restore FILE -y is --yes" {
    backup_run_closed restore "$LAB_SNAP" -y
    [ "$status" -eq 2 ]
    restored_order
}

@test "unattended: the flags may come before the subcommand's argument" {
    backup_run_closed --force restore "$LAB_SNAP"
    [ "$status" -eq 2 ]
    restored_order
}

@test "unattended: restore FILE --include-entries --yes recreates the deleted entry with its number" {
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    rm -f "$STUB_NVRAM/entries/0003"
    printf '0004,0002,0000,0001\n' > "$STUB_NVRAM/order"
    backup_run_closed restore "$LAB_SNAP" --include-entries --yes
    [ "$status" -eq 0 ]
    backup_nvram_has 0003
}

@test "unattended: restore FILE --dry-run asks nothing, needs no word and writes nothing" {
    backup_run_closed restore "$LAB_SNAP" --dry-run
    [ "$status" -eq 2 ]
    [ -z "$(writes)" ]
    damaged_order
}

@test "unattended: restore --yes --json is one document and says what answered" {
    backup_run_closed restore "$LAB_SNAP" --yes --json
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    printf '%s' "$output" | jq -e '[.findings[].id] | index("backup.restore.complete") != null' >/dev/null
    [[ "$stderr" == *"confirmation given by --yes"* ]]
}

# ── what no flag answers (the caller sees exit 5, never a silent success) ──

@test "needs confirmation: restore with no flag and no terminal exits 5 and writes nothing" {
    backup_run_closed restore "$LAB_SNAP"
    [ "$status" -eq 5 ]
    [ -z "$(writes)" ]
    damaged_order
}

@test "needs confirmation: --json says so with the id backup.restore.declined, apart from a failure" {
    backup_run_closed restore "$LAB_SNAP" --json
    [ "$status" -eq 5 ]
    printf '%s' "$output" | jq -e '[.findings[].id] | index("backup.restore.declined") != null' >/dev/null
    printf '%s' "$output" | jq -e '.summary.status == "abort"' >/dev/null
}

@test "needs confirmation: --auto alone is not an answer" {
    backup_run_closed restore "$LAB_SNAP" --auto
    [ "$status" -eq 5 ]
    [ -z "$(writes)" ]
}

@test "no flag lets an empty boot order through: --force and --yes exit 4 before any write" {
    export STUB_LAX=1
    cp "$LAB_SNAP" "$BATS_TEST_TMPDIR/s.json"
    sed -i 's/"boot_order":"0004,0003,0002,0000,0001"/"boot_order":"0100,0200"/' "$BATS_TEST_TMPDIR/s.json"
    local flag
    for flag in --force --yes "--force --yes"; do
        # shellcheck disable=SC2086
        backup_run_closed restore "$BATS_TEST_TMPDIR/s.json" $flag
        [ "$status" -eq 4 ]
    done
    [ -z "$(writes)" ]
    damaged_order
}

@test "no flag skips root: restore --yes as a plain user exits 7 before anything is read" {
    backup_run_user restore "$LAB_SNAP" --yes
    [ "$status" -eq 7 ]
    [ -z "$(writes)" ]
}

@test "no flag skips the run lock: restore --force with the lock held exits 8" {
    exec 9>"$LAMBOOT_LOCK_FILE"; flock -n 9
    backup_run_closed restore "$LAB_SNAP" --force
    exec 9>&-
    [ "$status" -eq 8 ]
    [ -z "$(writes)" ]
}

# ── the offline form of restore ──────────────────────────────────────────

@test "unattended: restore FILE --vars-file X --force and --yes (documented offline form)" {
    lbt_need virt-fw-vars
    [ -f /usr/share/OVMF/OVMF_VARS_4M.fd ] || skip "no OVMF_VARS template on this host"
    local vars="$BATS_TEST_TMPDIR/vm.fd" flag
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$vars"
    virt-fw-vars -i "$vars" --append-boot-filepath /EFI/BOOT/BOOTX64.EFI -o "$vars.1" >/dev/null 2>&1
    backup_run_closed save "$BATS_TEST_TMPDIR/vm.json" --vars-file "$vars.1"
    [ "$status" -eq 0 ]
    for flag in --force --yes; do
        cp "$vars.1" "$BATS_TEST_TMPDIR/dmg.fd"
        backup_run_closed restore "$BATS_TEST_TMPDIR/vm.json" --vars-file "$BATS_TEST_TMPDIR/dmg.fd" "$flag"
        [ "$status" -eq 0 ]
    done
    ! grep -q '^efibootmgr' "$STUB_LOG"
}

# ── the other subcommands never prompt ───────────────────────────────────

@test "unattended: save, save FILE --force, list, show and verify never wait for input" {
    backup_run_closed save pre-migration
    [ "$status" -eq 0 ]
    backup_run_closed list
    [ "$status" -eq 0 ]
    backup_run_closed show pre-migration
    [ "$status" -eq 0 ]
    backup_run_closed verify pre-migration
    [ "$status" -eq 0 ]
    backup_run_closed save "$BATS_TEST_TMPDIR/out.json"
    [ "$status" -eq 0 ]
    backup_run_closed save "$BATS_TEST_TMPDIR/out.json"
    [ "$status" -eq 4 ]
    backup_run_closed save "$BATS_TEST_TMPDIR/out.json" --force
    [ "$status" -eq 0 ]
}

@test "unattended, descriptor 0 closed: restore --force, restore --yes, delete --yes and save never read it" {
    backup_run_shut restore "$LAB_SNAP" --force
    [ "$status" -eq 2 ]
    restored_order
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    backup_run_shut restore "$LAB_SNAP" --yes
    [ "$status" -eq 2 ]
    restored_order
    backup_run_shut save pre-migration
    [ "$status" -eq 0 ]
    backup_run_shut delete pre-migration --yes
    [ "$status" -eq 0 ]
    [ ! -e "$LAMBOOT_BACKUP_ROOT/lamboot/pre-migration.json" ]
}

@test "descriptor 0 closed, no answer: restore and delete exit 5 as they did in 0.9.2, and write nothing" {
    backup_run_shut restore "$LAB_SNAP"
    [ "$status" -eq 5 ]
    damaged_order
    backup_run_shut save pre-migration
    backup_run_shut delete pre-migration
    [ "$status" -eq 5 ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/pre-migration.json" ]
}

# ── delete and the ESP restores (new in 0.10.0: --yes) ────────────────────

@test "unattended: delete LABEL --yes deletes; --force alone and --auto alone don't answer" {
    backup_run_closed save pre-migration
    backup_run_closed delete pre-migration --force
    [ "$status" -eq 5 ]
    backup_run_closed delete pre-migration --auto
    [ "$status" -eq 5 ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/pre-migration.json" ]
    backup_run_closed delete pre-migration --yes
    [ "$status" -eq 0 ]
    [ ! -e "$LAMBOOT_BACKUP_ROOT/lamboot/pre-migration.json" ]
}

@test "unattended: restore --esp-only --yes and --force put the ESP back" {
    backup_run_closed save esp-copy --esp-only --esp "$ESP"
    [ "$status" -eq 0 ]
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    local flag
    for flag in --yes --force; do
        printf 'corrupt' > "$ESP/EFI/BOOT/BOOTX64.EFI"
        backup_run_closed restore esp-copy --esp-only --esp "$ESP" "$flag"
        [ "$status" -eq 0 ]
        tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
    done
}

@test "unattended: restore --esp-only --include-disk takes --yes, not --force" {
    head -c 1048576 /dev/zero | tr '\0' 'P' > "$BATS_TEST_TMPDIR/part.img"
    cp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
    backup_run_closed save esp-copy --esp-only --include-disk --esp "$ESP" --esp-device "$BATS_TEST_TMPDIR/part.img"
    [ "$status" -eq 0 ]
    head -c 1048576 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/part.img"
    backup_run_closed restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/part.img" --force
    [ "$status" -eq 5 ]
    ! cmp -s "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
    backup_run_closed restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/part.img" --yes
    [ "$status" -eq 0 ]
    cmp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
}

# ── the documentation names the forms ────────────────────────────────────

@test "help restore documents --yes and --force, and says --force isn't deprecated by saying nothing of it" {
    backup_run_closed help restore
    [ "$status" -eq 0 ]
    [[ "$output" == *"--force"* ]]
    [[ "$output" == *"--yes"* ]]
    [[ "$output" != *"deprecat"* ]]
}

@test "help restore documents the exit codes, including 5 for not confirmed" {
    backup_run_closed help restore
    [[ "$output" == *"5 not confirmed"* ]]
    [[ "$output" == *"4 refused before any write"* ]]
}
