#!/usr/bin/env bats
# The documented unattended forms of lamboot-nvram, each run with nothing on
# stdin. Released 0.9.2 ran "clean --apply" and "restore --apply" with no prompt
# and rejected --yes and --force as unknown options; the spec and the doctor's
# registry list "--yes" for both. The rules these pin: with no terminal on
# standard input --apply is the consent, as in 0.9.2, after the backup and with
# every refusal unchanged; with a terminal the tool asks and --yes answers.
#
# efibootmgr, lsblk and unshare are stubs on PATH; the root check is replaced
# by as-root.py. Nothing here touches the real NVRAM.

load support/helpers

bats_require_minimum_version 1.5.0

setup() {
    NVRAM="$BATS_TEST_DIRNAME/../tools/lamboot-nvram"
    FIXDIR="$BATS_TEST_DIRNAME/fixtures/small/nvram-clone384"
    ASROOT="$FIXDIR/as-root.py"
    lbt_isolate_env
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"; chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    CALLS="$BATS_TEST_TMPDIR/efibootmgr.calls"; : > "$CALLS"
    export CALLS FIXDIR
    lbt_stub efibootmgr '
if [ "$1" = "-v" ]; then cat "${LBT_LISTING:-$FIXDIR/efibootmgr-v-clone384.txt}"; exit 0; fi
echo "$*" >> "$CALLS"
exit 0'
    lbt_stub lsblk 'echo "sda1 d6c9cd10-8cc7-4904-a071-ad94798cb9ad sda"
printf "%s\n" "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" >/dev/null'
    BK="$BATS_TEST_TMPDIR/bk"
}

# clean_as_root ARGS...: clean --category duplicate as root, stdin empty.
clean_as_root() { run --separate-stderr python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate "$@" < /dev/null; }

# restore_setup: a backup holding the full listing and a live system without Boot0003.
restore_setup() {
    mkdir -m 0700 "$BATS_TEST_TMPDIR/old"
    cp "$FIXDIR/efibootmgr-v-clone384.txt" "$BATS_TEST_TMPDIR/old/efibootmgr.pre.txt"
    awk '/^Boot0003/{skip=1; next} skip && /^ /{next} {skip=0; print}' "$FIXDIR/efibootmgr-v-clone384.txt" \
        | sed 's/^BootOrder: .*/BootOrder: 0004,0002,0000,0001,0006,0005/' > "$BATS_TEST_TMPDIR/live.txt"
    export LBT_LISTING="$BATS_TEST_TMPDIR/live.txt"
}
restore_as_root() { run --separate-stderr python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore "$@" --backup-dir "$BATS_TEST_TMPDIR/old" < /dev/null; }

# ── clean --apply ────────────────────────────────────────────────────────

@test "unattended: clean --apply --yes removes the duplicate and backs up first" {
    clean_as_root --apply --yes --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
    [ -f "$BK/efibootmgr.pre.txt" ]
    [ "$(stat -c %a "$BK")" = 700 ]
}

@test "unattended: -y is --yes" {
    clean_as_root --apply -y --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "unattended: the global flags may come before the subcommand" {
    run python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" --yes --quiet clean --category duplicate --apply --backup-dir "$BK" < /dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "unattended: --yes --force together are accepted" {
    clean_as_root --apply --yes --force --backup-dir "$BK"
    [ "$status" -eq 0 ]
}

@test "unattended: clean --apply --yes --json is one document with the backup directory" {
    clean_as_root --apply --yes --json --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    printf '%s' "$output" | jq -e --arg d "$BK" '.data.removed == ["0005"] and .data.backup_dir == $d' >/dev/null
}

@test "unattended: clean --apply --yes with --dry-run changes nothing" {
    clean_as_root --apply --yes --dry-run --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
    [ ! -e "$BK" ]
}

@test "unattended: a plain clean preview and inventory ask nothing" {
    run python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean < /dev/null
    [ "$status" -eq 0 ]
    run python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" inventory < /dev/null
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
}

# ── no terminal on standard input: --apply is the consent (as in 0.9.2) ──

@test "no terminal: a bare clean --apply proceeds, backs up first and exits 0" {
    clean_as_root --apply --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
    [ -f "$BK/efibootmgr.pre.txt" ]
    [[ "$stderr" == *"no terminal on standard input"* ]]
}

@test "no terminal: a bare clean --apply with stdin closed inside the command proceeds" {
    run bash -c 'python3 "$@" <&-' _ "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "no terminal: --force alone proceeds the same way" {
    clean_as_root --apply --force --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "no terminal: --json is one document and the exit is 0, not 5" {
    clean_as_root --apply --json --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
    printf '%s' "$output" | jq -e '.data.removed == ["0005"] and ([.findings[].id] | index("nvram.declined") == null)' >/dev/null
}

@test "no terminal: the backup comes first and a backup that can't be written still exits 4" {
    mkdir -m 0700 "$BK"
    : > "$BK/efibootmgr.pre.txt"
    clean_as_root --apply --backup-dir "$BK"
    [ "$status" -eq 4 ]
    [ ! -s "$CALLS" ]
}

@test "no terminal: --dry-run writes nothing, with or without --apply" {
    clean_as_root --apply --dry-run --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
    [ ! -e "$BK" ]
}

@test "no terminal: not root is still exit 7 and a held lock is still exit 8" {
    run "$NVRAM" clean --category duplicate --apply --backup-dir "$BK" < /dev/null
    [ "$status" -eq 7 ]
    exec 9>"$BATS_TEST_TMPDIR/lock"; flock -n 9
    clean_as_root --apply --backup-dir "$BK"
    exec 9>&-
    [ "$status" -eq 8 ]
    [ ! -s "$CALLS" ]
}

@test "descriptor 0 closed inside the command: clean --apply --yes, bare clean --apply and restore --apply --yes all run" {
    run bash -c 'python3 "$@" <&-' _ "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --yes --backup-dir "$BK"
    [ "$status" -eq 0 ]
    restore_setup
    run bash -c 'python3 "$@" <&-' _ "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore --apply --yes --backup-dir "$BATS_TEST_TMPDIR/old"
    [ "$status" -eq 0 ]
    grep -q -- '-C -b 0003' "$CALLS"
}

# ── a terminal on standard input: the tool asks ──

@test "terminal: nothing typed (the person walks away) asks, exits 5 and writes nothing" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BK"
    [ "$status" -eq 5 ]
    [ ! -s "$CALLS" ]
    [ ! -e "$BK" ]
    [[ "$stderr" == *"type clean to proceed"* ]]
}

@test "terminal: a wrong word exits 5 and writes nothing" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" yes python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BK"
    [ "$status" -eq 5 ]
    [ ! -s "$CALLS" ]
}

@test "terminal: the typed word proceeds" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" clean python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "terminal: --yes answers it without reading the terminal" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --yes --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
}

@test "terminal: --force alone is not an answer" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --force --backup-dir "$BK"
    [ "$status" -eq 5 ]
    [ ! -s "$CALLS" ]
}

@test "terminal: --dry-run asks nothing and writes nothing" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --dry-run --backup-dir "$BK"
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
}

@test "terminal: --json names a declined run with the id nvram.declined, apart from a failure" {
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --json --backup-dir "$BK"
    [ "$status" -eq 5 ]
    printf '%s' "$output" | jq -e '[.findings[].id] | index("nvram.declined") != null' >/dev/null
    printf '%s' "$output" | jq -e '.summary.status == "abort"' >/dev/null
}

@test "--yes doesn't skip root: a plain user gets exit 7 before anything is asked or written" {
    run "$NVRAM" clean --category duplicate --apply --yes --backup-dir "$BK" < /dev/null
    [ "$status" -eq 7 ]
    [ ! -s "$CALLS" ]
}

@test "--yes doesn't skip the run lock: a held lock exits 8" {
    exec 9>"$BATS_TEST_TMPDIR/lock"; flock -n 9
    clean_as_root --apply --yes --backup-dir "$BK"
    exec 9>&-
    [ "$status" -eq 8 ]
    [ ! -s "$CALLS" ]
}

@test "--yes doesn't skip the backup: one that can't be written exits 4 and removes nothing" {
    mkdir -m 0700 "$BK"
    : > "$BK/efibootmgr.pre.txt"
    clean_as_root --apply --yes --backup-dir "$BK"
    [ "$status" -eq 4 ]
    [ ! -s "$CALLS" ]
}

# ── restore --apply ──────────────────────────────────────────────────────

@test "unattended: restore --apply --yes recreates the entry and puts it back in the order" {
    restore_setup
    restore_as_root --apply --yes
    [ "$status" -eq 0 ]
    grep -qxF -- '-C -b 0003 -d /dev/sda -p 1 -l \EFI\debian\shimx64.efi -L debian' "$CALLS"
    grep -qx -- '-o 0004,0003,0002,0000,0001,0006,0005' "$CALLS"
}

@test "unattended: restore --apply --yes --json is one document" {
    restore_setup
    restore_as_root --apply --yes --json
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | jq -s length)" -eq 1 ]
}

@test "no terminal: a bare restore --apply proceeds, as in 0.9.2" {
    restore_setup
    restore_as_root --apply
    [ "$status" -eq 0 ]
    grep -qxF -- '-C -b 0003 -d /dev/sda -p 1 -l \EFI\debian\shimx64.efi -L debian' "$CALLS"
    grep -qx -- '-o 0004,0003,0002,0000,0001,0006,0005' "$CALLS"
    [[ "$stderr" == *"no terminal on standard input"* ]]
}

@test "no terminal: restore --apply --force proceeds the same way" {
    restore_setup
    restore_as_root --apply --force
    [ "$status" -eq 0 ]
}

@test "terminal: restore --apply asks, and nothing typed exits 5 with nothing written" {
    restore_setup
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore --apply --backup-dir "$BATS_TEST_TMPDIR/old"
    [ "$status" -eq 5 ]
    [ ! -s "$CALLS" ]
}

@test "terminal: restore --apply with the typed word, and with --yes, proceeds" {
    restore_setup
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" restore python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore --apply --backup-dir "$BATS_TEST_TMPDIR/old"
    [ "$status" -eq 0 ]
    : > "$CALLS"
    run --separate-stderr python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore --apply --yes --backup-dir "$BATS_TEST_TMPDIR/old"
    [ "$status" -eq 0 ]
    grep -q -- '-C -b 0003' "$CALLS"
}

@test "unattended: restore --apply --yes --dry-run changes nothing" {
    restore_setup
    restore_as_root --apply --yes --dry-run
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
}

@test "unattended: restore with nothing to restore exits 3 with or without --yes" {
    mkdir -m 0700 "$BATS_TEST_TMPDIR/old"
    cp "$FIXDIR/efibootmgr-v-clone384.txt" "$BATS_TEST_TMPDIR/old/efibootmgr.pre.txt"
    restore_as_root --apply --yes
    [ "$status" -eq 3 ]
    restore_as_root --apply
    [ "$status" -eq 3 ]
}

@test "the registry documents the exit codes a caller sees, including 5 for not confirmed" {
    run "$NVRAM" --dump-registry
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.subcommands[] | select(.name == "clean") | .notes | contains("5 not confirmed") and contains("2 partly done")' >/dev/null
}

# ── an entry comes back as it was ────────────────────────────────────────

# load_option LABEL OPTIONS-HEX: an EFI_LOAD_OPTION with an empty device path.
load_option() {
    python3 -c 'import sys; print((bytes.fromhex("010000000400") + sys.argv[1].encode("utf-16-le") + b"\0\0" + bytes.fromhex("7fff0400" + sys.argv[2])).hex())' "$1" "$2"
}
options_stub() {
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"; mkdir -p "$LAMBOOT_EFIVARS_DIR"
    lbt_stub efibootmgr '
if [ "$1" = "-v" ]; then cat "${LBT_LISTING:-$FIXDIR/efibootmgr-v-clone384.txt}"; exit 0; fi
echo "$*" >> "$CALLS"
while [ $# -gt 0 ]; do [ "$1" = "-@" ] && od -An -tx1 -v "$2" | tr -d " \n" >> "$CALLS.options"; shift; done
exit 0'
}

@test "restore --apply gives a recreated entry its options back, byte for byte" {
    restore_setup; options_stub
    printf '0003 %s\n' "$(load_option debian 570049004e00ff00)" > "$BATS_TEST_TMPDIR/old/nvram-load-options.txt"
    restore_as_root --apply --yes
    [ "$status" -eq 0 ]
    grep -q -- '-C -b 0003 ' "$CALLS"
    [ "$(cat "$CALLS.options")" = 570049004e00ff00 ]
}

@test "restore --apply doesn't take another entry under the same number for the saved one" {
    restore_setup; options_stub
    printf 'Boot0003* Other\tHD(1,GPT,d6c9cd10-8cc7-4904-a071-ad94798cb9ad,0x800,0x1e8000)/File(\\EFI\\other\\x.efi)\n' >> "$BATS_TEST_TMPDIR/live.txt"
    restore_as_root --apply --yes
    [ "$status" -eq 0 ]
    grep -E -q -- '^-C -b (000[0-9A-F]) .*shimx64' "$CALLS"
    ! grep -q -- '-C -b 0003 ' "$CALLS"
}
