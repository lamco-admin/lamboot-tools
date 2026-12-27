#!/usr/bin/env bats
# lamboot-repair plan execution: no eval (T1-10), a backup before the first
# change (T1-11 a), fstab edits (T1-11 d), the run lock (T1-27), mount state
# (T1-28), honest results (LABC-08), the health variables (T5-03), and the
# option loop (T1-09).

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
}

@test "a directory named x';touch PWNED;' on the ESP is only a word: nothing runs, the plan quotes it" {
    mv "$RH_ESP/EFI/debian" "$RH_ESP/EFI/x';touch PWNED;'"
    rm "$RH_ESP/EFI/LamBoot/shimx64.efi" "$BOOT/BOOTX64.EFI"
    printf 'ID=other\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    cd "$BATS_TEST_TMPDIR"
    rh_repair --auto -v
    [ ! -e "$BATS_TEST_TMPDIR/PWNED" ]
    [ -f "$BOOT/BOOTX64.EFI" ]
    [[ "$stderr" == *"touch PWNED"* ]]
    [[ "$stderr" == *"'\\''"* ]] || [[ "$stderr" == *"x'"* ]]
}

@test "a name with a control character never becomes a step" {
    rm "$BOOT/BOOTX64.EFI"
    rh_secure_boot off
    rm "$RH_ESP/EFI/debian/shimx64.efi" "$RH_ESP/EFI/LamBoot/shimx64.efi" "$RH_ESP/EFI/LamBoot/lambootx64.efi"
    mkdir -p "$RH_ESP/EFI/odd"$'\x1f'"dir"
    rh_fake_grub "$RH_ESP/EFI/odd"$'\x1f'"dir/grubx64.efi" ODD
    rh_repair --auto
    [ ! -e "$BOOT/BOOTX64.EFI" ] || ! grep -q 'GRUB-ODD' "$BOOT/BOOTX64.EFI"
}

@test "the plan source has no eval" {
    ! grep -nE '^[^#]*\beval\b' "$RH_REPAIR"
}

@test "a backup of every file a step changes exists before the first change, and the envelope names it" {
    rm "$BOOT/BOOTX64.EFI"
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -f "$dir/SUCCESS.flag" ]
    grep -q '/dev/vda1' "$dir/files$LAMBOOT_ETC_ROOT/etc/fstab"
    printf '%s' "$output" | jq -e '[.actions_taken[] | select(.result == "ok" and .backup_ref == null)] | length == 0' >/dev/null
}

@test "a backup that can't be made stops the run with exit 4 and changes nothing" {
    rm "$BOOT/BOOTX64.EFI"
    chmod 0500 "$LAMBOOT_BACKUP_ROOT"
    before=$(rh_tree "$RH_ESP")
    rh_repair --auto
    chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "fstab without a final newline: the new line is on its own line" {
    printf '/dev/vda1 / ext4 defaults 0 1' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto
    [ "$status" -eq 0 ]
    [ "$(wc -l < "$LAMBOOT_ETC_ROOT/etc/fstab")" -eq 2 ]
    [ "$(awk 'NF != 6' "$LAMBOOT_ETC_ROOT/etc/fstab" | wc -l)" -eq 0 ]
    head -1 "$LAMBOOT_ETC_ROOT/etc/fstab" | grep -qx '/dev/vda1 / ext4 defaults 0 1'
}

@test "a comment that mentions the mount point doesn't count as an fstab entry" {
    printf '# %s was on /dev/sda1 during installation\n/dev/vda1 / ext4 defaults 0 1\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto
    [ "$status" -eq 0 ]
    grep -q "^UUID=AAAA-BBBB $RH_ESP vfat" "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "a longer mount point that starts with the ESP's isn't mistaken for it" {
    printf '/dev/vda1 / ext4 defaults 0 1\n/dev/vda5 %s2 ext4 defaults 0 2\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto
    [ "$status" -eq 0 ]
    grep -q "^UUID=AAAA-BBBB $RH_ESP vfat" "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "the fstab entry is not added twice, and an existing one is left alone" {
    cp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.before"
    rh_repair --auto
    [ "$status" -eq 3 ]
    cmp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.before"
}

@test "a second run while another holds the lock exits 8 and changes nothing" {
    lbt_need flock
    ( exec 9>>"$LAMBOOT_LOCK_FILE"; flock -n 9 && sleep 4 ) &
    holder=$!
    sleep 0.5
    rm "$BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP")
    rh_repair --auto
    kill "$holder" 2>/dev/null || true; wait "$holder" 2>/dev/null || true
    [ "$status" -eq 8 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "a read-only ESP is remounted for the fallback write and is read-only again" {
    rh_mount_esp "ro,relatime,fmask=0077"
    rm "$BOOT/BOOTX64.EFI"
    rh_repair --auto
    [ "$status" -eq 0 ]
    [ -f "$BOOT/BOOTX64.EFI" ]
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
}

@test "SIGTERM during a write puts a read-only ESP back to read-only" {
    rh_mount_esp "ro,relatime"
    rm "$BOOT/BOOTX64.EFI"
    rh_stub_cp 'case "$*" in *lamboot-tmp*) sleep 3 ;; esac'
    bash "$RH_ASROOT" "$RH_REPAIR" --auto >/dev/null 2>&1 &
    pid=$!
    for _ in $(seq 1 60); do
        [[ "$(cut -f4 "$RH_MNT")" == rw,* ]] && break
        sleep 0.1
    done
    [[ "$(cut -f4 "$RH_MNT")" == rw,* ]]
    kill -TERM "$pid"
    wait "$pid" || true
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
}

@test "a failing step is reported as failed with a nonzero exit, not as 'ok: Applied 0 of 2'" {
    rm "$BOOT/BOOTX64.EFI"
    rh_stub_cp 'case "$*" in *lamboot-tmp*) echo "cp: stub failure" >&2; exit 1 ;; esac'
    rh_repair --auto
    [ "$status" -ne 0 ]
    [[ "$stderr" != *"ok: Applied 0 of"* ]]
    [[ "$stderr" == *"failed"* ]]
}

@test "a crash counter below the policy threshold is not a crash loop (default threshold 3)" {
    printf '\x07\x00\x00\x00\x02' > "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    printf '\x07\x00\x00\x00\x02' > "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id | startswith("repair.lamboot"))] | length == 0' >/dev/null
}

@test "a counter at the threshold is a crash loop, and the reset step clears the counter as well as the state" {
    printf '\x07\x00\x00\x00\x01' > "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    printf '\x07\x00\x00\x00\x03' > "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    rh_repair --auto
    [ "$status" -eq 0 ]
    [ "$(od -An -t u1 -j4 -N1 "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001" | tr -d ' ')" = 2 ]
    [ "$(od -An -t u1 -j4 -N1 "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001" | tr -d ' ')" = 0 ]
}

@test "the policy's crash_threshold decides: 4 with a threshold of 5 is not a crash loop" {
    printf 'crash_threshold = 5\n' > "$RH_ESP/EFI/LamBoot/policy.toml"
    printf '\x07\x00\x00\x00\x02' > "$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    printf '\x07\x00\x00\x00\x04' > "$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    rh_repair --dry-run --json
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "repair.lamboot.crash_loop")] | length == 0' >/dev/null
}

@test "--risk-limit safe skips a moderate step" {
    rh_fake_grub "$BOOT/BOOTX64.EFI" GRUBFB
    rh_repair --auto --risk-limit safe
    grep -q 'GRUB-GRUBFB' "$BOOT/BOOTX64.EFI"
}

@test "--fix-fstab runs only the fstab step" {
    rm "$BOOT/BOOTX64.EFI"
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --auto --fix-fstab
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    grep -q '^UUID=AAAA-BBBB' "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "every value flag as the last word is a usage error (exit 1), none spins" {
    for opt in --risk-limit --nvram --offline --backup-dir; do
        rh_repair "$opt"
        [ "$status" -eq 1 ] || { echo "$opt exited $status" >&2; return 1; }
        [[ "$stderr" == *"$opt needs a value"* ]]
    done
}

@test "a bad --risk-limit value, an unknown option and a word after -- are usage errors" {
    rh_repair --risk-limit bogus
    [ "$status" -eq 1 ]
    rh_repair --frobnicate
    [ "$status" -eq 1 ]
    rh_repair --dry-run -- extra
    [ "$status" -eq 1 ]
}

@test "--backup-dir puts the run's backup in that directory" {
    rm "$BOOT/BOOTX64.EFI"
    mkdir -m 0700 "$BATS_TEST_TMPDIR/mybackups"
    rh_repair --auto --backup-dir "$BATS_TEST_TMPDIR/mybackups" --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [[ "$dir" == "$BATS_TEST_TMPDIR/mybackups/"* ]]
    [ -f "$dir/SUCCESS.flag" ]
}

@test "--suggest-next-command prints one command and changes nothing" {
    rm "$BOOT/BOOTX64.EFI"
    before=$(rh_tree "$RH_ESP")
    rh_repair --suggest-next-command
    [ "$status" -eq 0 ]
    [[ "$output" == *"lamboot-repair"* ]]
    [ "$(printf '%s\n' "$output" | wc -l)" -eq 1 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ -z "$(rh_calls '^(mount|umount|sync)')" ]
}
