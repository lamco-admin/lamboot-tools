#!/usr/bin/env bats
# What the first round left open and the completions found: Method B saved the
# live ISO's fstab, the /dev rewrite missed virtio and Xen disks, --offline and
# the closing report go through the library, and lamboot-reader's drift check.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers

setup() { mc_setup; }
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# ── Method B backs up the target's files, not the live ISO's ──────────────

@test "Method B's Phase 3 doesn't save the live system's fstab as the backup" {
    dir=$(migrate_backup_dir migrate)
    run bash -c '
        source "$1"
        OPT_METHOD=B; OPT_DISK="$3"; OPT_BACKUP_DIR="$2"
        phase3_save_system_files' _ "$MIG_TOOL" "$dir" "$ROOTDISK" </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$dir/fstab.pre-rewrite" ]
}

@test "Method A's Phase 3 still saves fstab" {
    dir=$(migrate_backup_dir migrate)
    run bash -c '
        source "$1"
        OPT_METHOD=A; OPT_DISK="$3"; OPT_BACKUP_DIR="$2"
        phase3_save_system_files' _ "$MIG_TOOL" "$dir" "$ROOTDISK" </dev/null
    [ -e "$dir/fstab.pre-rewrite" ]
}

@test "Phase 5b saves the mounted target's fstab, and its checksum is listed" {
    dir=$(migrate_backup_dir migrate)
    mkdir -p "$BATS_TEST_TMPDIR/target/etc"
    printf 'UUID=TARGET / ext4 defaults 0 1\n' > "$BATS_TEST_TMPDIR/target/etc/fstab"
    run bash -c '
        source "$1"
        OPT_BACKUP_DIR="$2"; LAMBOOT_TARGET_ROOT="$3"
        phase5b_save_target_files' _ "$MIG_TOOL" "$dir" "$BATS_TEST_TMPDIR/target" </dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$dir/fstab.pre-rewrite")" = "UUID=TARGET / ext4 defaults 0 1" ]
    grep -q 'fstab.pre-rewrite' "$dir/SHA256SUMS"
}

@test "a Method B backup with no fstab (the run stopped before Phase 5b) can still be rolled back, and rollback writes nothing into this system's /etc" {
    OTHER=$(migrate_fake_disk vdd a1b2c3d4)
    export STUB_SIZE_vdd=3145728
    dir=$(migrate_to_uefi_backup "$OTHER")
    # Phase 3 of Method B saves no file of the system.
    rm "$dir/fstab.pre-rewrite" "$dir/default-grub"
    printf 'format 1\nmethod B\nbootloader grub-efi\nesp_size_mb 550\ndisk %s\nroot_disk %s\n' "$OTHER" "$OTHER" > "$dir/run-state.txt"
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt disk-identity.txt > SHA256SUMS)
    before=$(cat "$LAMBOOT_ETC_ROOT/etc/fstab")
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Method B"* ]]
    [ "$before" = "$(cat "$LAMBOOT_ETC_ROOT/etc/fstab")" ]
    grep -q "^dd if=$dir/mbr-raw.bin of=$OTHER " "$STUB_LOG"
}

# ── virtio and Xen disks in fstab ────────────────────────────────────────

@test "verify check 8 fails on /dev/vd and /dev/xvd entries" {
    export MIG_FIRMWARE=uefi
    for dev in /dev/vda1 /dev/xvda2 /dev/mmcblk0p1; do
        printf '%s / ext4 defaults 0 1\n' "$dev" > "$LAMBOOT_ETC_ROOT/etc/fstab"
        run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --json </dev/null
        [ "$(printf '%s' "$output" | jq -r '.findings[] | select(.id == "migrate.verify.fstab_uuid") | .status')" = fail ] || { echo "$dev" >&2; return 1; }
    done
}

# ── --offline, the closing report ────────────────────────────────────────

@test "--offline is exit 6 for every subcommand, and the message names the subcommand" {
    for sub in to-uefi to-lamboot verify rollback status preflight; do
        run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$sub" --offline "$ROOTDISK" </dev/null
        [ "$status" -eq 6 ] || { echo "$sub: $status" >&2; return 1; }
        [[ "$output" == *"lamboot-migrate $sub has no offline form"* ]]
    done
}

@test "verify ends with the library's summary line" {
    export MIG_FIRMWARE=uefi
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify </dev/null
    [[ "$output" == *"Summary: "*" exit code: "* ]]
}

# ── lamboot-reader: drift between grub.cfg and /etc/default/grub ──────────

# reader_stub EXITCODE: a lamboot-reader that answers compare-cmdline wherever the
# bridge puts it among the arguments, and logs every call.
reader_stub() {
    mkdir -p "$LAMBOOT_ETC_ROOT/boot/grub"
    : > "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
    printf '#!/bin/bash\nprintf "%%s\\n" "lamboot-reader $*" >> "$STUB_LOG"\ncase " $* " in *" compare-cmdline "*) ;; *) exit 1 ;; esac\n[[ %s -eq 2 ]] && echo "GRUB_CMDLINE_LINUX_DEFAULT differs: quiet vs quiet splash"\nexit %s\n' "$1" "$1" > "$BATS_TEST_TMPDIR/stubs/lamboot-reader"
    chmod +x "$BATS_TEST_TMPDIR/stubs/lamboot-reader"
}

drift() { run --separate-stderr bash -c 'source "$1"; LAMBOOT_JSON=1; migrate_reader_drift_check; printf "%s\n" "$LAMBOOT_JSON_FINDINGS" | jq -r ".id + \" \" + .status"' _ "$MIG_TOOL" </dev/null; }

@test "no lamboot-reader is a skip, not an error" {
    run bash -c 'source "$1"; READER_BIN_OVERRIDE=/nonexistent/lamboot-reader; migrate_reader_drift_check; echo "rc=$?"; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"rc=0"* ]]
    [[ "$output" == *"drift wasn't checked"* ]]
}

@test "exit 0 means the menu and /etc/default/grub agree" {
    reader_stub 0
    run bash -c 'source "$1"; migrate_reader_drift_check; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"agree"* ]]
}

@test "exit 2 is drift, a warning that names the fix" {
    reader_stub 2
    run bash -c 'source "$1"; migrate_reader_drift_check; echo "rc=$?"; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"rc=0"* ]]
    [[ "$output" == *"drifted"* ]]
}

@test "any other exit is reported as a skip" {
    reader_stub 5
    run bash -c 'source "$1"; migrate_reader_drift_check; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"couldn't compare"* ]]
}

@test "the reader's blscfg refusal is an info skip, not a failure of the reader" {
    reader_stub 0
    printf '#!/bin/bash\necho "lamboot-reader: [blscfg-unread] words that may change" >&2\nexit 1\n' > "$BATS_TEST_TMPDIR/stubs/lamboot-reader"
    run --separate-stderr bash -c 'source "$1"; LAMBOOT_JSON=1; migrate_reader_drift_check; printf "%s\n" "$LAMBOOT_JSON_FINDINGS" | jq -r ".id + \" \" + .severity + \" \" + .status + \" \" + .context.reason"' _ "$MIG_TOOL" </dev/null
    [ "$output" = "migrate.reader.failed info skip blscfg-unread" ]
}

@test "to-lamboot runs the drift check before lamboot-install writes anything" {
    export MIG_FIRMWARE=uefi
    reader_stub 2
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot </dev/null
    [ "$status" -eq 0 ]
    [[ "$output" == *"drifted"* ]]
    [ "$(grep -n '^lamboot-reader .*compare-cmdline' "$STUB_LOG" | head -1 | cut -d: -f1)" -lt "$(grep -n '^lamboot-install' "$STUB_LOG" | head -1 | cut -d: -f1)" ]
}

@test "preflight for a LamBoot conversion lists the drift check, and one for grub-efi doesn't" {
    reader_stub 2
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method A --disk "$ROOTDISK" --bootloader lamboot --json </dev/null
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "migrate.reader.cmdline_drift")'
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" preflight --method A --disk "$ROOTDISK" --json </dev/null
    ! printf '%s' "$output" | jq -e '.findings[] | select(.id | startswith("migrate.reader."))'
}

@test "the reader is told where grub.cfg is: a Fedora layout under /boot/grub2 is read there" {
    reader_stub 0
    rm -f "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot/grub2"; : > "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    run bash -c 'source "$1"; migrate_reader_drift_check; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"agree"* ]]
    grep -q -- "--grub-cfg $LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg --default-grub $LAMBOOT_ETC_ROOT/etc/default/grub " "$STUB_LOG"
}

@test "a system with no grub.cfg is a skip that says so, and the reader isn't run" {
    reader_stub 0
    rm -f "$LAMBOOT_ETC_ROOT/boot/grub/grub.cfg"
    run bash -c 'source "$1"; migrate_reader_drift_check; echo "rc=$?"; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$MIG_TOOL" </dev/null
    [[ "$output" == *"rc=0"* ]]
    [[ "$output" == *"menu wasn't found"* ]]
    ! grep -q '^lamboot-reader' "$STUB_LOG"
}

@test "the drift check comes from the library's bridge, not a copy in the tool" {
    [ "$(bash -c 'shopt -s extdebug; source "$1"; declare -F reader_run' _ "$MIG_TOOL" | awk '{ print $3 }')" = "$MIG_REPO/lib/lamboot-reader-bridge.sh" ]
    ! grep -q 'timeout 20 lamboot-reader' "$MIG_TOOL"
}

# ── a rollback saves what it is about to overwrite ───────────────────────

@test "rollback saves the current fstab in a backup of its own before it restores the old one" {
    OTHER=$(migrate_fake_disk vdd a1b2c3d4)
    export STUB_SIZE_vdd=3145728
    export STUB_ROOT_SOURCE="$OTHER" STUB_BACKING_DISKS="$OTHER"
    dir=$(migrate_to_uefi_backup "$OTHER")
    printf 'UUID=NOW / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    migrate_run_stdin restore-running-disk rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    saved=$(find "$LAMBOOT_BACKUP_ROOT"/lamboot-rollback-* -name fstab -path '*/files/*')
    [ "$(cat "$saved")" = "UUID=NOW / ext4 defaults 0 1" ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/fstab")" = "UUID=0000 / ext4 defaults 0 1" ]
}

@test "when that backup can't be made the rollback stops before any write" {
    OTHER=$(migrate_fake_disk vdd a1b2c3d4)
    export STUB_SIZE_vdd=3145728
    dir=$(migrate_to_uefi_backup "$OTHER")
    chmod 500 "$LAMBOOT_BACKUP_ROOT"
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    [ "$status" -eq 4 ]
    mc_assert_nothing_written
}
