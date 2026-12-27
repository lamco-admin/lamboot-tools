#!/usr/bin/env bats
# The sample timer and service for a scheduled `lamboot-backup save`
# (contrib/systemd, decision row 40 of the revised plan). They're samples: the
# packages put them under the examples directory, and nothing enables them.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    SAMPLES="$BK_REPO/contrib/systemd"
    SVC="$SAMPLES/lamboot-backup.service"
    TMR="$SAMPLES/lamboot-backup.timer"
}

@test "the sample service and timer exist and say they aren't installed or enabled" {
    [ -f "$SVC" ] && [ -f "$TMR" ]
    head -n 1 "$SVC" | grep -q '^# Sample, not installed or enabled by any package'
    head -n 1 "$TMR" | grep -q '^# Sample, not installed or enabled by any package'
}

@test "the service saves under a dated label, skips a label that exists, and is a oneshot" {
    grep -q '^Type=oneshot$' "$SVC"
    grep -q '^ExecStart=.*lamboot-backup show "\$label".*|| exec /usr/bin/lamboot-backup save "\$label"' "$SVC"
    grep -q 'label=auto-\$(date +%%Y%%m%%d)' "$SVC"
    grep -q '^ConditionPathExists=/sys/firmware/efi$' "$SVC"
}

@test "the service is sandboxed and still allows the store and the run lock" {
    grep -q '^NoNewPrivileges=yes$' "$SVC"
    grep -q '^PrivateTmp=yes$' "$SVC"
    grep -q '^ProtectHome=yes$' "$SVC"
    grep -q '^ProtectSystem=full$' "$SVC"
    ! grep -q '^ProtectSystem=strict$' "$SVC"
}

@test "the timer runs weekly, catches up after a missed run and is wanted by timers.target" {
    grep -q '^OnCalendar=weekly$' "$TMR"
    grep -q '^Persistent=true$' "$TMR"
    grep -q '^RandomizedDelaySec=' "$TMR"
    grep -q '^WantedBy=timers.target$' "$TMR"
}

# run_unit DAY: the unit's own ExecStart line, run by /bin/sh as systemd runs
# it, with the tool replaced by the test harness (root and the stub efibootmgr)
# and `date +%Y%m%d` answered with DAY. The unit's /bin/sh is bash here: the
# suite's power fence is exported shell functions, which dash drops.
run_unit() {
    local day="$1" line wrapper="$BATS_TEST_TMPDIR/bin/lamboot-backup"
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/bash\nexec bash "%s" "%s" "$@" < /dev/null\n' "$BK_HARNESS/as-root.sh" "$BK_TOOL" > "$wrapper"
    # Only the unit's own `date +%Y%m%d` is answered; the tool's own calls (run id,
    # timestamps) reach the real date.
    printf '#!/bin/sh\nif [ "$*" = "+%%Y%%m%%d" ]; then printf %%s "%s"; exit 0; fi\nexec "%s" "$@"\n' \
        "$day" "$(command -v date)" > "$BATS_TEST_TMPDIR/bin/date"
    chmod +x "$wrapper" "$BATS_TEST_TMPDIR/bin/date"
    line=$(grep '^ExecStart=' "$SVC" | cut -d= -f2- | sed 's/%%/%/g' | sed -e "s|/usr/bin/lamboot-backup|$wrapper|g" -e 's|^/bin/sh -c|bash -c|')
    run --separate-stderr env PATH="$BATS_TEST_TMPDIR/bin:$PATH" bash -c "$line"
    [ "$status" -eq 0 ] || { echo "unit line: $line"; echo "$output"; echo "$stderr"; }
}

store_sums() { find "$LAMBOOT_BACKUP_ROOT" -type f | LC_ALL=C sort | xargs -r sha256sum; }

@test "the unit's line saves a label with the day in it" {
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    run_unit 20270102
    [ "$status" -eq 0 ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/auto-20270102.json" ]
}

@test "a second run the same day is a no-op that exits 0, and the next day saves again" {
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    run_unit 20270102; [ "$status" -eq 0 ]
    before=$(store_sums)
    run_unit 20270102; [ "$status" -eq 0 ]
    [ "$(store_sums)" = "$before" ]
    run_unit 20270103; [ "$status" -eq 0 ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/auto-20270103.json" ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/auto-20270102.json" ]
}

@test "the saved snapshot verifies" {
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-damaged.txt"
    run_unit 20270102; [ "$status" -eq 0 ]
    backup_run verify auto-20270102
    [ "$status" -eq 0 ]
}

@test "systemd-analyze verify accepts the sample units" {
    command -v systemd-analyze >/dev/null || skip "systemd-analyze not installed"
    # The Documentation= line names a man page that only an installed package has.
    d="$BATS_TEST_TMPDIR/samples"; mkdir -p "$d/bin"
    printf '#!/bin/sh\nexit 0\n' > "$d/bin/lamboot-backup"; chmod +x "$d/bin/lamboot-backup"
    for f in lamboot-backup.service lamboot-backup.timer; do
        sed -e "s|/usr/bin/lamboot-backup|$d/bin/lamboot-backup|g" -e '/^Documentation=/d' < "$SAMPLES/$f" > "$d/$f"
    done
    run systemd-analyze verify "$d/lamboot-backup.service" "$d/lamboot-backup.timer"
    echo "$output" >&2
    [ "$status" -eq 0 ]
    ! grep -F "lamboot-backup" <<< "$output"
}

@test "make install puts the samples under the examples directory and enables nothing" {
    stage="$BATS_TEST_TMPDIR/stage"
    run make -C "$BK_REPO" install DESTDIR="$stage" PREFIX=/usr
    [ "$status" -eq 0 ]
    [ -f "$stage/usr/share/doc/lamboot-tools/examples/systemd/lamboot-backup.service" ]
    [ -f "$stage/usr/share/doc/lamboot-tools/examples/systemd/lamboot-backup.timer" ]
    [ -z "$(find "$stage" -name 'lamboot-backup.*' -path '*lib/systemd*')" ]
    [ -z "$(find "$stage" -path '*.wants*')" ]
}
