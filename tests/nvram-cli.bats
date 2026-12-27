#!/usr/bin/env bats
# lamboot-nvram against the form of efibootmgr output the lab guests print.
# efibootmgr, lsblk and unshare are stubs on PATH that log every call; nothing
# here touches the real NVRAM, a mount or sudo.

load support/helpers

setup() {
    NVRAM="$BATS_TEST_DIRNAME/../tools/lamboot-nvram"
    FIXDIR="$BATS_TEST_DIRNAME/fixtures/small/nvram-clone384"
    ASROOT="$FIXDIR/as-root.py"
    lbt_isolate_env
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    mkdir -p "$LAMBOOT_BACKUP_ROOT"; chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    CALLS="$BATS_TEST_TMPDIR/efibootmgr.calls"; : > "$CALLS"
    export CALLS FIXDIR
    # -v prints the fixture named in $LBT_LISTING; every other call is logged,
    # with the backup directory's file list captured at the time of a change.
    lbt_stub efibootmgr '
if [ "$1" = "-v" ]; then cat "${LBT_LISTING:-$FIXDIR/efibootmgr-v-clone384.txt}"; exit 0; fi
echo "$*" >> "$CALLS"
case "$*" in *-B*|*-C*|*-o*) ls "$LBT_BK" >> "$CALLS.at-change" 2>/dev/null ;; esac
exit 0'
}

lsblk_with() {
    lbt_stub lsblk "case \"\$*\" in *PARTTYPE*) printf '%s' '$2' ;; *) printf '%s\n' $1 ;; esac"
}

@test "nvram inventory on the clone's real efibootmgr output shows the loader paths and the duplicate" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad c506e6ed-944d-45b5-a56e-ecf04af7658a" ""
    run "$NVRAM" inventory
    [ "$status" -eq 0 ]
    [[ "$output" == *'Boot0003* debian  ->  \EFI\debian\shimx64.efi'* ]]
    [[ "$output" == *'! Boot0005 [duplicate] duplicate of Boot0003'* ]]
}

@test "nvram clean preview names the duplicate the old parser never saw" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad c506e6ed-944d-45b5-a56e-ecf04af7658a" ""
    run "$NVRAM" clean --category duplicate
    [ "$status" -eq 0 ]
    [[ "$output" == *"would delete Boot0005 [duplicate]"* ]]
}

@test "nvram with no lsblk on PATH calls no entry stale (T1-15)" {
    mkdir -p "$BATS_TEST_TMPDIR/only"
    for b in efibootmgr python3 env bash sh cat; do ln -s "$(PATH="$PATH" command -v $b)" "$BATS_TEST_TMPDIR/only/$b"; done
    PATH="$BATS_TEST_TMPDIR/only" run /usr/bin/env python3 "$NVRAM" clean
    [ "$status" -eq 0 ]
    [[ "$output" == *"not evaluated: dangling: lsblk isn't installed"* ]]
    [[ "$output" != *"Boot0003 [dangling]"* ]]
    [[ "$output" != *"Boot0006"* ]]
    PATH="$BATS_TEST_TMPDIR/only" run /usr/bin/env python3 "$NVRAM" clean --category dangling
    [ "$status" -eq 7 ]
    [[ "$output" == *"can't evaluate dangling"* ]]
    [ ! -s "$CALLS" ]
}

@test "nvram clean --apply at a terminal without the typed word asks, exits 5 and calls nothing" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ""
    run python3 "$FIXDIR/with-terminal.py" EOF python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BATS_TEST_TMPDIR/bk"
    [ "$status" -eq 5 ]
    [ ! -s "$CALLS" ]
    [ ! -e "$BATS_TEST_TMPDIR/bk" ]
}

@test "nvram clean --apply --yes runs with stdin closed: it backs up, then removes" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ""
    # stdin is closed inside the command: closing it on `run` itself would hand
    # descriptor 0 to run's capture pipe, and a prompt would then wait forever.
    run bash -c 'python3 "$@" <&-' _ "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --yes --backup-dir "$BATS_TEST_TMPDIR/bk"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
    [ -f "$BATS_TEST_TMPDIR/bk/efibootmgr.pre.txt" ]
}

@test "nvram clean --apply backs up before the first change and sets the file modes" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ""
    export LBT_BK="$BATS_TEST_TMPDIR/bk"
    run python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" clean --category duplicate --apply --backup-dir "$BATS_TEST_TMPDIR/bk" <<< "clean"
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "-b 0005 -B" ]
    grep -qx SUCCESS.flag "$CALLS.at-change"
    grep -qx nvram-efibootmgr.txt "$CALLS.at-change"
    [ "$(stat -c %a "$BATS_TEST_TMPDIR/bk")" = 700 ]
    ( cd "$BATS_TEST_TMPDIR/bk" && sha256sum --check --strict --quiet SHA256SUMS )
}

@test "nvram restore re-creates with -C and puts the entry back in its place" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ""
    lbt_stub lsblk 'echo "sda1 d6c9cd10-8cc7-4904-a071-ad94798cb9ad sda"'
    mkdir -m 0700 "$BATS_TEST_TMPDIR/old"
    cp "$FIXDIR/efibootmgr-v-clone384.txt" "$BATS_TEST_TMPDIR/old/efibootmgr.pre.txt"
    # the live listing: Boot0003 gone, order without it
    awk '/^Boot0003/{skip=1; next} skip && /^ /{next} {skip=0; print}' "$FIXDIR/efibootmgr-v-clone384.txt" \
        | sed 's/^BootOrder: .*/BootOrder: 0004,0002,0000,0001,0006,0005/' > "$BATS_TEST_TMPDIR/live.txt"
    export LBT_LISTING="$BATS_TEST_TMPDIR/live.txt"
    run python3 "$ASROOT" "$BATS_TEST_TMPDIR/lock" restore --apply --backup-dir "$BATS_TEST_TMPDIR/old" <<< "restore"
    [ "$status" -eq 0 ]
    grep -qxF -- '-C -b 0003 -d /dev/sda -p 1 -l \EFI\debian\shimx64.efi -L debian' "$CALLS"
    grep -qx -- '-o 0004,0003,0002,0000,0001,0006,0005' "$CALLS"
    [ "$(grep -c -- '-c ' "$CALLS")" -eq 0 ]
}

@test "nvram accepts the toolkit's global flags before and after the subcommand" {
    lsblk_with "d6c9cd10-8cc7-4904-a071-ad94798cb9ad" ""
    run "$NVRAM" --json inventory
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.tool == "lamboot-nvram" and .data.entries[3].loader == "\\EFI\\debian\\shimx64.efi"' > /dev/null
    run "$NVRAM" clean --dry-run --yes --force -q --no-color --category duplicate
    [ "$status" -eq 0 ]
}

@test "nvram usage errors exit 1 and --offline exits 6" {
    run "$NVRAM" clean --bogus
    [ "$status" -eq 1 ]
    run "$NVRAM" clean --category bogus
    [ "$status" -eq 1 ]
    run "$NVRAM" inventory --offline /dev/sdz
    [ "$status" -eq 6 ]
}

@test "nvram dead-os: an ESP tree without the vendor directory makes the entry a candidate" {
    esp="$BATS_TEST_TMPDIR/esp"; mkdir -p "$esp/EFI/LamBoot"; : > "$esp/EFI/LamBoot/shimx64.efi"
    lbt_stub lsblk "case \"\$*\" in
        *PARTTYPE*) printf 'NAME=\"sda1\" PARTUUID=\"d6c9cd10-8cc7-4904-a071-ad94798cb9ad\" PARTTYPE=\"c12a7328-f81f-11d2-ba4b-00a0c93ec93b\" MOUNTPOINT=\"$esp\"\n' ;;
        *) echo d6c9cd10-8cc7-4904-a071-ad94798cb9ad ;; esac"
    run "$NVRAM" clean --category dead-os
    [ "$status" -eq 0 ]
    [[ "$output" == *'would delete Boot0005 [dead-os] \EFI\debian\ is absent from every ESP'* ]]
    [[ "$output" == *'Boot0003 [dead-os]'* ]]
    [[ "$output" != *"Boot0004 [dead-os]"* ]]
}
