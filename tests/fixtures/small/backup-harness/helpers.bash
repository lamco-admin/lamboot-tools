# shellcheck shell=bash
# Shared setup for the lamboot-backup tests (tests/backup-*.bats).
# Loaded with: load fixtures/small/backup-harness/helpers
#
# Nothing here touches the real system. efibootmgr is a stub that keeps its
# state in files under $BK_NVRAM and logs every call to $STUB_LOG; the backup
# store is a directory under the test's scratch area (LAMBOOT_BACKUP_ROOT, which
# the library honors for non-root only).

BK_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
BK_TOOL="$BK_REPO/tools/lamboot-backup"
BK_HARNESS="$BK_REPO/tests/fixtures/small/backup-harness"
BK_LAB="$BK_REPO/tests/fixtures/small/backup-lab-clone384"

bats_require_minimum_version 1.5.0

backup_setup() {
    export LAMBOOT_LIB_DIR="$BK_REPO/lib"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lamboot-tools.lock"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"
    export LAMBOOT_STRICT_JSON=1
    export STUB_LOG="$BATS_TEST_TMPDIR/stub-calls.log"
    export STUB_NVRAM="$BATS_TEST_TMPDIR/nvram"
    export BK_FIRMWARE=uefi
    export LAMBOOT_ETC_ROOT="$BATS_TEST_TMPDIR/root"
    mkdir -p "$TMPDIR" "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT" "$LAMBOOT_EFIVARS_DIR" "$STUB_NVRAM" "$BATS_TEST_TMPDIR/stubs"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    # CI runs in containers, whose overlay root looks like live media. The mark
    # that says it's a container is looked for under LAMBOOT_ETC_ROOT.
    mkdir -p "$LAMBOOT_ETC_ROOT/run"
    : > "$LAMBOOT_ETC_ROOT/run/.containerenv"
    : > "$STUB_LOG"
    cp "$BK_HARNESS/efibootmgr-stub" "$BATS_TEST_TMPDIR/stubs/efibootmgr"
    chmod +x "$BATS_TEST_TMPDIR/stubs/efibootmgr"
    PATH="$BATS_TEST_TMPDIR/stubs:$PATH"
    # Secure Boot on, Setup Mode off, as on the lab guest.
    printf '\x06\x00\x00\x00\x01' > "$LAMBOOT_EFIVARS_DIR/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    printf '\x06\x00\x00\x00\x00' > "$LAMBOOT_EFIVARS_DIR/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    printf '\x07\x00\x00\x00\x02' > "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    printf '\x07\x00\x00\x00\x00' > "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
}

# backup_load_nvram FILE: load the state of the stub from the output of
# `efibootmgr -v` (the lab captures are in $BK_LAB). The disk the entries live
# on is described by `parts`.
backup_load_nvram() {
    local src="$1" line num
    rm -rf "$STUB_NVRAM"; mkdir -p "$STUB_NVRAM/entries"
    : > "$STUB_NVRAM/parts"
    local cur=""
    while IFS= read -r line; do
        case "$line" in
            BootCurrent:*) printf '%s\n' "${line#BootCurrent: }" > "$STUB_NVRAM/current" ;;
            Timeout:*)     line="${line#Timeout: }"; printf '%s\n' "${line% seconds}" > "$STUB_NVRAM/timeout" ;;
            BootNext:*)    printf '%s\n' "${line#BootNext: }" > "$STUB_NVRAM/next" ;;
            BootOrder:*)   printf '%s\n' "${line#BootOrder: }" > "$STUB_NVRAM/order" ;;
            Boot[0-9A-F][0-9A-F][0-9A-F][0-9A-F]*)
                num="${line:4:4}"; cur="$STUB_NVRAM/entries/$num"; printf '%s\n' "$line" > "$cur" ;;
            ' '*) [[ -n "$cur" ]] && printf '%s\n' "$line" >> "$cur" ;;
        esac
    done < "$src"
    # The lab guest's ESP: partition 1 of /dev/sda.
    printf 'd6c9cd10-8cc7-4904-a071-ad94798cb9ad /dev/sda 1\n' > "$STUB_NVRAM/parts"
    backup_make_lsblk
}

backup_make_lsblk() {
    cat > "$BATS_TEST_TMPDIR/stubs/lsblk" <<'LSBLK'
#!/bin/bash
printf '%s\n' "lsblk $*" >> "${STUB_LOG:-/dev/null}"
[[ -n "${STUB_LSBLK_FAIL:-}" ]] && exit 1
# lsblk -rpno NAME,PKNAME,PARTUUID, as util-linux 2.38 answers: it has no PARTN
# column and lists nothing when asked for one. The partition number is in sysfs.
[[ "$*" != *PARTN[,\ ]* ]] || { echo "lsblk: unknown column: PARTN,PARTUUID" >&2; exit 1; }
while read -r uuid disk part; do
    [[ -n "$uuid" ]] || continue
    mkdir -p "$LAMBOOT_ETC_ROOT/sys/class/block/${disk##*/}$part"
    printf '%s\n' "$part" > "$LAMBOOT_ETC_ROOT/sys/class/block/${disk##*/}$part/partition"
    printf '%s%s %s %s\n' "$disk" "$part" "$disk" "$uuid"
done < "$STUB_NVRAM/parts"
exit 0
LSBLK
    chmod +x "$BATS_TEST_TMPDIR/stubs/lsblk"
}

backup_require_jq() { lbt_need jq; }

# backup_nvram_order: the BootOrder the stub holds now.
backup_nvram_order() { cat "$STUB_NVRAM/order" 2>/dev/null; }
backup_nvram_has() { [[ -f "$STUB_NVRAM/entries/${1^^}" ]]; }

# backup_run ARGS...: the tool as root, stdin closed.
backup_run() {
    run --separate-stderr bash "$BK_HARNESS/as-root.sh" "$BK_TOOL" "$@" < /dev/null
}
# backup_run_closed ARGS...: the tool as root with nothing on stdin, which is
# what a cron job or a systemd unit without StandardInput gives it. A read ends
# at once with end of input, so a run that succeeds never needed a typed word.
# (A truly closed descriptor 0 is reused by the first file the tool opens, and a
# read of that hangs a failing test instead of failing it.)
backup_run_closed() {
    run --separate-stderr bash "$BK_HARNESS/as-root.sh" "$BK_TOOL" "$@" < /dev/null
}
# backup_run_typed TEXT ARGS...: the same with TEXT typed on stdin.
backup_run_typed() {
    local text="$1"; shift
    run --separate-stderr bash -c 'printf "%s\n" "$1" | bash "$2" "$3" "${@:4}"' _ "$text" "$BK_HARNESS/as-root.sh" "$BK_TOOL" "$@"
}
# backup_run_user ARGS...: the tool as the plain test user (no root fake; the
# firmware mode is still the fixture's, never the test machine's).
backup_run_user() {
    run --separate-stderr bash "$BK_HARNESS/as-user.sh" "$BK_TOOL" "$@" < /dev/null
}
