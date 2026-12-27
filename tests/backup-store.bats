#!/usr/bin/env bats
# The backup store: label snapshots in <root>/lamboot, per-run directories in
# <root>/lamboot-TOOL-RUNID, legacy <root>/lamboot-backup-RUNID.json files.
# save, list, show, verify, delete and restore resolve an id, a label or a path.
# The root is a scratch directory (LAMBOOT_BACKUP_ROOT, honored for non-root only).

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    STORE="$LAMBOOT_BACKUP_ROOT/lamboot"
    LEGACY_ID="2026-12-24T23-10-25-a1b2c3"
}

# make_run_dir TOOL RUNID: a finished 5.5 backup directory of TOOL.
make_run_dir() {
    local d="$LAMBOOT_BACKUP_ROOT/lamboot-$1-$2"
    mkdir -m 0700 "$d"
    printf 'pre-image\n' > "$d/payload.txt"
    printf '{"schema_version":"v1","tool":"%s","run_id":"%s","timestamp":"2026-12-20T10:00:00Z","command":"lamboot-%s"}\n' "$1" "$2" "$1" > "$d/MANIFEST.json"
    ( cd "$d" && sha256sum payload.txt > SHA256SUMS )
    : > "$d/SUCCESS.flag"
}
make_legacy() { cp "$BK_LAB/snapshot-0.9.2-s.json" "$LAMBOOT_BACKUP_ROOT/lamboot-backup-$LEGACY_ID.json"; }

# ── save and the label (B1) ──────────────────────────────────────────────

@test "save LABEL writes STORE/LABEL.json and list shows it (T1-06: not ./LABEL)" {
    cd "$BATS_TEST_TMPDIR"
    backup_run save pre-migration
    [ "$status" -eq 0 ]
    [ -f "$STORE/pre-migration.json" ]
    [ ! -e "$BATS_TEST_TMPDIR/pre-migration" ]
    [ "$(stat -c %a "$STORE/pre-migration.json")" = "600" ]
    [ "$(stat -c %a "$STORE")" = "700" ]
    backup_run list
    [[ "$output" == *"pre-migration"* ]]
    [[ "$output" != *"(none)"* ]]
}

@test "a second save with the same label exits 4 and keeps the first (no silent overwrite)" {
    backup_run save pre-migration
    cp "$STORE/pre-migration.json" "$BATS_TEST_TMPDIR/first.json"
    backup_run save pre-migration
    [ "$status" -eq 4 ]
    cmp "$STORE/pre-migration.json" "$BATS_TEST_TMPDIR/first.json"
    [[ "$output$stderr" == *"already exists"* ]]
}

@test "--force replaces a label" {
    backup_run save pre-migration
    printf '0003,0004,0000,0001\n' > "$STUB_NVRAM/order"
    backup_run save pre-migration --force
    [ "$status" -eq 0 ]
    [ "$(jq -r .nvram.boot_order "$STORE/pre-migration.json")" = "0003,0004,0000,0001" ]
}

@test "save with no argument saves STORE/RUNID.json" {
    backup_run save
    [ "$status" -eq 0 ]
    local f
    f=$(ls "$STORE"/*.json)
    [[ "$f" =~ /20[0-9-]+T[0-9-]+-[0-9a-f]{6}\.json$ ]]
}

@test "a word with a slash or .json is a path, and --output is the explicit form" {
    backup_run save "$BATS_TEST_TMPDIR/x.json"
    [ -f "$BATS_TEST_TMPDIR/x.json" ]
    backup_run save --output "$BATS_TEST_TMPDIR/y.json"
    [ -f "$BATS_TEST_TMPDIR/y.json" ]
    [ ! -d "$STORE" ]
}

@test "save to a path needs no root" {
    backup_run_user save "$BATS_TEST_TMPDIR/p.json"
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/p.json" ]
}

@test "save LABEL as a plain user exits 7 before it writes" {
    backup_run_user save pre-migration
    [ "$status" -eq 7 ]
    [ ! -d "$STORE" ]
}

@test "a label that could leave the store is refused" {
    local bad
    for bad in .. .hidden -x 'a b' "$(printf 'a%.0s' {1..101})"; do
        backup_run save -- "$bad"
        [ "$status" -ne 0 ] || { echo "accepted '$bad'" >&2; return 1; }
    done
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "--backup-dir is the store: save, list and restore use it" {
    local d="$BATS_TEST_TMPDIR/mnt-store"
    mkdir -m 0700 "$d"
    backup_run save before-repair --backup-dir "$d"
    [ -f "$d/before-repair.json" ]
    backup_run list --backup-dir "$d"
    [[ "$output" == *"before-repair"* ]]
    backup_run restore before-repair --backup-dir "$d" --dry-run
    [ "$status" -eq 0 ] || [ "$status" -eq 3 ]
}

@test "a --backup-dir that is relative, missing or writable by others is refused" {
    backup_run list --backup-dir relative/dir
    [ "$status" -eq 1 ]
    backup_run list --backup-dir "$BATS_TEST_TMPDIR/nope"
    [ "$status" -eq 1 ]
    mkdir "$BATS_TEST_TMPDIR/open"; chmod 0777 "$BATS_TEST_TMPDIR/open"
    backup_run list --backup-dir "$BATS_TEST_TMPDIR/open"
    [ "$status" -eq 1 ]
}

# ── list (B2) ────────────────────────────────────────────────────────────

@test "list shows ids, labels, dates, tool and whether each verifies, newest first" {
    make_legacy
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    backup_run save pre-migration
    backup_run list
    [ "$status" -eq 0 ]
    [[ "$output" == *"ID"*"LABEL"*"DATE"*"TOOL"*"KIND"*"VERIFIED"* ]]
    [[ "$output" == *"$LEGACY_ID"* ]]
    [[ "$output" == *"2026-12-20T10-00-00-aaaaaa"*"migrate"* ]]
    local first
    # Rows only: a line that merely prints a path (the store can sit under a
    # directory whose name holds one of these words) is not a backup row.
    first=$(printf '%s\n' "$output" | grep -vF "$BATS_TEST_TMPDIR" | grep -E 'pre-migration|migrate|a1b2c3' | head -1)
    [[ "$first" == *"pre-migration"* ]]
}

@test "list --json is one document with one finding per backup" {
    make_legacy
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    backup_run save pre-migration
    backup_run list --json
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    [ "$(printf '%s' "$output" | jq '[.findings[] | select(.id == "backup.list.snapshot")] | length')" -eq 3 ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "backup.list.snapshot") | .context.verified] | all(. == "ok" or . == "unchecked")' >/dev/null
}

@test "list marks an incomplete or damaged backup directory" {
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    rm "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-aaaaaa/SUCCESS.flag"
    make_run_dir repair 2026-12-21T10-00-00-bbbbbb
    printf 'changed\n' > "$LAMBOOT_BACKUP_ROOT/lamboot-repair-2026-12-21T10-00-00-bbbbbb/payload.txt"
    backup_run list
    [[ "$output" == *"INCOMPLETE"* ]]
    [[ "$output" == *"FAILED"* ]]
}

@test "list on an empty store says so" {
    backup_run list
    [ "$status" -eq 0 ]
    [[ "$output" == *"(none)"* ]]
}

@test "a legacy lamboot-backup-RUNID.json file is listed (0.9.2 wrote them) and unchecked" {
    make_legacy
    backup_run list
    [[ "$output" == *"$LEGACY_ID"* ]]
    [[ "$output" == *"unchecked"* ]]
}

@test "list --backup-dir DIR lists the label files, run directories and legacy files of that one directory" {
    local d="$BATS_TEST_TMPDIR/mnt"
    mkdir -m 0700 "$d"
    cp "$BK_LAB/snapshot-0.9.2-s.json" "$d/lamboot-backup-$LEGACY_ID.json"
    cp "$BK_LAB/snapshot-0.9.2-s.json" "$d/pre-migration.json"
    mkdir -m 0700 "$d/lamboot-nvram-2026-12-20T10-00-00-aaaaaa"
    : > "$d/lamboot-nvram-2026-12-20T10-00-00-aaaaaa/SUCCESS.flag"
    printf '{"tool":"nvram"}\n' > "$d/lamboot-nvram-2026-12-20T10-00-00-aaaaaa/MANIFEST.json"
    backup_run list --backup-dir "$d"
    [[ "$output" == *"pre-migration"* ]]
    [[ "$output" == *"$LEGACY_ID"* ]]
    [[ "$output" == *"2026-12-20T10-00-00-aaaaaa"* ]]
}

@test "list runs unprivileged and doesn't ask for root (W1-16)" {
    backup_run_user list
    [ "$status" -eq 0 ]
    backup_run_user list --offline /nonexistent --dry-run
    [ "$status" -eq 6 ]
}

# ── show, restore by id ──────────────────────────────────────────────────

@test "show and restore find a legacy file by its run id" {
    make_legacy
    backup_run show "$LEGACY_ID"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Boot0003* debian"* ]]
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    backup_run_typed restore restore "$LEGACY_ID"
    [ "$status" -eq 2 ]
    [ "$(backup_nvram_order)" = "0004,0003,0000,0001" ]
}

@test "show a label, by path, and a run directory" {
    backup_run save pre-migration
    backup_run show pre-migration
    [[ "$output" == *"Label:        pre-migration"* ]]
    backup_run show "$STORE/pre-migration.json"
    [ "$status" -eq 0 ]
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    backup_run show 2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 0 ]
    [[ "$output" == *"Tool:      migrate"* ]]
    [[ "$output" == *"payload.txt"* ]]
}

@test "the lamboot-TOOL-RUNID and TOOL-RUNID forms name a directory" {
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    backup_run show lamboot-migrate-2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 0 ]
    backup_run show migrate-2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 0 ]
}

@test "a name two backups answer to is refused, not guessed" {
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    make_run_dir repair 2026-12-20T10-00-00-aaaaaa
    backup_run show 2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 1 ]
    [[ "$stderr$output" == *"more than one"* ]]
}

@test "an unknown id says so and points at list" {
    backup_run show nothing-here
    [ "$status" -eq 1 ]
    [[ "$stderr$output" == *"lamboot-backup list"* ]]
}

# ── verify (B3) ──────────────────────────────────────────────────────────

@test "verify a run directory: intact, then a changed stored file exits 2, a missing SUCCESS.flag exits 4" {
    make_run_dir migrate 2026-12-20T10-00-00-aaaaaa
    backup_run verify 2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 0 ]
    printf 'changed\n' > "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-aaaaaa/payload.txt"
    backup_run verify 2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 2 ]
    printf 'pre-image\n' > "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-aaaaaa/payload.txt"
    rm "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-aaaaaa/SUCCESS.flag"
    backup_run verify 2026-12-20T10-00-00-aaaaaa
    [ "$status" -eq 4 ]
}

@test "verify a label snapshot by label and a flipped byte exits 2" {
    backup_run save pre-migration
    backup_run verify pre-migration
    [ "$status" -eq 0 ]
    sed -i 's/"boot_current":"0004"/"boot_current":"0005"/' "$STORE/pre-migration.json"
    backup_run verify pre-migration
    [ "$status" -eq 2 ]
}

@test "verify a file that isn't a snapshot exits 4" {
    printf 'not json\n' > "$BATS_TEST_TMPDIR/junk.json"
    backup_run verify "$BATS_TEST_TMPDIR/junk.json"
    [ "$status" -eq 4 ]
}

# ── delete (B3) ──────────────────────────────────────────────────────────

@test "delete LABEL removes it after the word delete is typed, and logs it" {
    backup_run save pre-migration
    backup_run_typed delete delete pre-migration
    [ "$status" -eq 0 ]
    [ ! -e "$STORE/pre-migration.json" ]
    grep -q 'deleted .*pre-migration.json' "$STORE/delete.log"
}

@test "delete without the typed word exits 5 and keeps the backup" {
    backup_run save pre-migration
    backup_run delete pre-migration
    [ "$status" -eq 5 ]
    [ -f "$STORE/pre-migration.json" ]
}

@test "delete --yes answers the confirmation with stdin closed" {
    backup_run save pre-migration
    backup_run_closed delete pre-migration --yes
    [ "$status" -eq 0 ]
    [ ! -e "$STORE/pre-migration.json" ]
}

@test "delete --force alone doesn't answer the confirmation: it only lifts the newest-backup protection" {
    backup_run save pre-migration
    backup_run_closed delete pre-migration --force
    [ "$status" -eq 5 ]
    [ -f "$STORE/pre-migration.json" ]
}

@test "delete --force --yes on the newest backup of a tool deletes it with stdin closed" {
    make_run_dir migrate 2026-12-20T10-00-00-bbbbbb
    backup_run_closed delete 2026-12-20T10-00-00-bbbbbb --force --yes
    [ "$status" -eq 0 ]
    [ ! -d "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-bbbbbb" ]
}

@test "delete --dry-run removes nothing and exits 0" {
    backup_run save pre-migration
    backup_run delete pre-migration --dry-run
    [ "$status" -eq 0 ]
    [ -f "$STORE/pre-migration.json" ]
    [[ "$output$stderr" == *"Would delete"* ]]
}

@test "delete never takes a path, and never follows a link out of the store" {
    backup_run delete /etc/hostname
    [ "$status" -eq 1 ]
    printf 'precious\n' > "$BATS_TEST_TMPDIR/outside.txt"
    mkdir -p "$STORE"
    ln -s "$BATS_TEST_TMPDIR/outside.txt" "$STORE/evil.json"
    backup_run_typed delete delete evil
    [ -f "$BATS_TEST_TMPDIR/outside.txt" ]
}

@test "delete refuses the newest successful backup of a tool unless --force, and deletes an older one" {
    make_run_dir migrate 2026-12-19T10-00-00-aaaaaa
    make_run_dir migrate 2026-12-20T10-00-00-bbbbbb
    backup_run_typed delete delete 2026-12-20T10-00-00-bbbbbb
    [ "$status" -eq 4 ]
    [ -d "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-20T10-00-00-bbbbbb" ]
    backup_run_typed delete delete 2026-12-19T10-00-00-aaaaaa
    [ "$status" -eq 0 ]
    [ ! -d "$LAMBOOT_BACKUP_ROOT/lamboot-migrate-2026-12-19T10-00-00-aaaaaa" ]
    backup_run_typed delete delete 2026-12-20T10-00-00-bbbbbb --force
    [ "$status" -eq 0 ]
}

@test "delete as a plain user exits 7" {
    backup_run_user delete anything
    [ "$status" -eq 7 ]
}

@test "delete takes the run lock: a held lock refuses it with 8" {
    backup_run save pre-migration
    exec 9>"$LAMBOOT_LOCK_FILE"; flock -n 9
    backup_run_typed delete delete pre-migration
    [ "$status" -eq 8 ]
    exec 9>&-
    [ -f "$STORE/pre-migration.json" ]
}
