#!/usr/bin/env bats
# lamboot-diagnose --offline scans the target and nothing of the host (T2-01).
# offline_setup, which needs root, a disk and mounts, is replaced by a function
# that points the scan at a fixture tree; the commands only the running host
# can answer are stubs that fail loudly and leave a trace if they are called.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
    cd "$BATS_TEST_TMPDIR"
    TOOL="$BATS_TEST_DIRNAME/../tools/lamboot-diagnose"
}

# poison NAME...: stubs that record the call and fail.
poison() {
    local n
    for n in "$@"; do
        dc_stub "$n" "echo \"$n \$*\" >> '$BATS_TEST_TMPDIR/host-calls.log'; echo 'HOST COMMAND CALLED' >&2; exit 99"
    done
}

# offline_scan FIXTURE [ARGS...]: run an offline scan of the fixture through the driver.
offline_scan() {
    local name="$1"; shift
    dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
    if [[ -n "${EXTRA_ENTRY:-}" ]]; then
        mkdir -p "$BATS_TEST_TMPDIR/fx/esp/loader/entries"
        printf 'title x\nlinux %s\n' "$EXTRA_ENTRY" > "$BATS_TEST_TMPDIR/fx/esp/loader/entries/x.conf"
    fi
    : > "$BATS_TEST_TMPDIR/disk.img"
    poison efibootmgr mokutil bootctl systemd-detect-virt systemctl lamboot-inspect
    dc_stub findmnt "case \"\$*\" in *'$BATS_TEST_TMPDIR/fx/esp'*FSTYPE*|*FSTYPE*'$BATS_TEST_TMPDIR/fx/esp'*) echo vfat ;; *'$BATS_TEST_TMPDIR/fx/esp'*) echo /dev/loop9p1 ;; *) echo \"findmnt \$*\" >> '$BATS_TEST_TMPDIR/host-calls.log'; echo 'HOST COMMAND CALLED' >&2; exit 99 ;; esac"
    dc_stub lsblk "case \"\$*\" in *PARTTYPE*) echo c12a7328-f81f-11d2-ba4b-00a0c93ec93b ;; esac"
    dc_stub blkid "echo gpt"
    dc_stub mountpoint "exit 1"
    cat > "$BATS_TEST_TMPDIR/overrides.sh" <<OVR
offline_setup() {
    LAMBOOT_OFFLINE_ACTIVE=1
    LAMBOOT_OFFLINE_LOOP_DEV=/dev/loop9
    LAMBOOT_OFFLINE_ESP='$BATS_TEST_TMPDIR/fx/esp'
    LAMBOOT_OFFLINE_ROOT='${OFFLINE_ROOT-$BATS_TEST_TMPDIR/fx/root}'
}
_efi_sysfs_dir() { echo touched >> '$BATS_TEST_TMPDIR/host-sysfs-read'; printf '%s' /nonexistent; }
OVR
    dc_driver lamboot-diagnose "$BATS_TEST_TMPDIR/overrides.sh"
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img" "$@"
}

@test "--offline with a path that doesn't exist exits 4 with one message and scans nothing" {
    run --separate-stderr "$TOOL" --offline /var/tmp/lbtools-w5-no-such-disk
    [ "$status" -eq 4 ]
    [ "$(printf '%s\n' "$stderr" | wc -l)" -eq 1 ]
    [[ "$stderr" == *"does not exist"* ]]
    [ -z "$output" ]
}

@test "--offline --json with a missing path prints one envelope and no host findings" {
    run --separate-stderr "$TOOL" --json --offline /var/tmp/lbtools-w5-no-such-disk
    [ "$status" -eq 4 ]
    echo "$output" | jq -e '[.findings[].id] == ["toolkit.refused_unsafe"]' >/dev/null
}

@test "--offline with an unreadable image exits 4" {
    [ "$(id -u)" -ne 0 ] || skip "root reads everything"
    : > "$BATS_TEST_TMPDIR/locked.img"
    chmod 000 "$BATS_TEST_TMPDIR/locked.img"
    run --separate-stderr "$TOOL" --offline "$BATS_TEST_TMPDIR/locked.img"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"can't be read"* ]]
}

@test "--offline with a directory exits 4" {
    run --separate-stderr "$TOOL" --offline "$BATS_TEST_TMPDIR"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"neither a block device nor an image file"* ]]
}

@test "--offline as the last word is a usage error, not a hang" {
    run --separate-stderr timeout 5 "$TOOL" --offline
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"needs a value"* ]]
}

@test "an offline scan reads the target's tree and calls no host-only command" {
    offline_scan diagnose-fedora-201
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/host-calls.log" ]
    [ ! -e "$BATS_TEST_TMPDIR/host-sysfs-read" ]
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .title | test("3 kernel")' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.grub.present")' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "bls.count") | .title | test("4 BLS entries")' >/dev/null
}

@test "every host-only check reports itself skipped with 'no offline form'" {
    offline_scan diagnose-ubuntu-120
    local id
    for id in boot_mode.uefi boot_entries.count secure_boot.enabled vm.type lamboot.mark_success lamboot.inspect_available; do
        echo "$output" | jq -e --arg id "$id" '.findings[] | select(.id == $id) | .status == "skip" and (.message | startswith("no offline form"))' >/dev/null \
            || { echo "no offline skip for $id" >&2; return 1; }
    done
}

@test "an offline scan of a Fedora tree never shows the host's own boot entries" {
    offline_scan diagnose-fedora-140-setupmode
    ! echo "$output" | jq -e '.findings[] | select(.message | test("Boot[0-9A-F]{4}"))' >/dev/null
}

@test "a target with no root filesystem skips the checks that need one instead of reading the host's" {
    OFFLINE_ROOT="" offline_scan diagnose-fedora-201
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .status == "skip" and (.message | test("no root filesystem"))' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "skip"' >/dev/null
    [ ! -e "$BATS_TEST_TMPDIR/host-calls.log" ]
}

@test "the offline scan's exit code follows the target's findings" {
    offline_scan diagnose-ubuntu-120
    # Critical needs positive evidence that nothing boots: no EFI binary at all
    # (a shim or an unnamed one left behind would not be that).
    find "$BATS_TEST_TMPDIR/fx/esp/EFI" -iname '*.efi' -delete
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img"
    [ "$status" -eq 2 ]
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.count") | .severity == "critical"' >/dev/null
}

# With the root unread (LVM inside the disk), a kernel under /boot can't be
# seen, which isn't the same as missing.
@test "with no root filesystem a boot entry's files aren't called missing" {
    OFFLINE_ROOT='' EXTRA_ENTRY=/boot/vmlinuz-gone offline_scan diagnose-fedora-201 --category bls
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "bls.entry_files" and .status != "skip")] | length == 0' >/dev/null
    printf '%s' "$output" | jq -e '[.findings[] | select(.id == "bls.entry_files")] | length > 0' >/dev/null
}

# The ESP is mounted under /run for the scan; the target's fstab names the
# place it has on its own system.
@test "offline, an ESP the target's fstab mounts at /boot/efi is in its fstab" {
    dc_materialize diagnose-ubuntu-120 "$BATS_TEST_TMPDIR/fx0"
    printf 'PARTUUID=aaaa / ext4 defaults 0 1\nPARTUUID=bbbb /boot/efi vfat umask=077 0 2\n' > "$BATS_TEST_TMPDIR/fstab"
    offline_scan diagnose-ubuntu-120
    cp "$BATS_TEST_TMPDIR/fstab" "$BATS_TEST_TMPDIR/fx/root/etc/fstab"
    run --separate-stderr lamboot-diagnose-driver --json --offline "$BATS_TEST_TMPDIR/disk.img" --category fstab
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "pass"' >/dev/null
}
