#!/usr/bin/env bats
# Method B writes its backup into the live system's memory. The run keeps a copy
# on the converted disk, and rollback and status find it there.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    export LG_TARGET_TREE="$BATS_TEST_TMPDIR/tree"
    mkdir -p "$LG_TARGET_TREE/etc" "$LG_TARGET_TREE/usr/sbin" "$LG_TARGET_TREE/usr/bin" "$LG_TARGET_TREE/usr/lib/grub/i386-pc"
    printf 'ID=debian\n' > "$LG_TARGET_TREE/etc/os-release"
    : > "$LG_TARGET_TREE/usr/bin/apt-get"; chmod +x "$LG_TARGET_TREE/usr/bin/apt-get"
    printf 'UUID=1111-2222 / ext4 defaults 0 1\n' > "$LG_TARGET_TREE/etc/fstab"
    : > "$LG_TARGET_TREE/usr/lib/grub/i386-pc/normal.mod"
    printf '#!/bin/sh\n' > "$LG_TARGET_TREE/usr/sbin/grub-install"
    chmod +x "$LG_TARGET_TREE/usr/sbin/grub-install"
    # What the loader installers would leave, so the run reaches its end.
    mkdir -p "$LG_TARGET_TREE/boot/efi/EFI/BOOT" "$LG_TARGET_TREE/boot/efi/EFI/debian" "$LG_TARGET_TREE/boot/grub"
    migrate_fake_pe "$LG_TARGET_TREE/boot/efi/EFI/debian/grubx64.efi"
    cp "$LG_TARGET_TREE/boot/efi/EFI/debian/grubx64.efi" "$LG_TARGET_TREE/boot/efi/EFI/BOOT/BOOTX64.EFI"
    printf 'menuentry x {\n  linux /boot/vmlinuz-1\n}\n' > "$LG_TARGET_TREE/boot/grub/grub.cfg"
    : > "$LG_TARGET_TREE/boot/vmlinuz-1"
    export STUB_DISK_SERIAL=SER1 STUB_UUID_vdb1=1111-2222 STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    : > "$BATS_TEST_TMPDIR/dev/live"
    : > "$VDB"1
    lg_grub_disk "$VDB"
    export STUB_PARTS="$VDB 0\n${VDB}1 1" STUB_SIZE_vdb=3145728
    TARGET="$LAMBOOT_ETC_ROOT/mnt/lamboot-target"
    # A chroot that resolves the ESP's paths inside the target.
    cat > "$BATS_TEST_TMPDIR/stubs/chroot" <<'CHROOT'
#!/bin/bash
printf '%s\n' "chroot $*" >> "$STUB_LOG"
root="$1"; shift
args=()
for a in "$@"; do [[ "$a" != /boot/* ]] || a="$root$a"; args+=("$a"); done
exec "${args[@]}"
CHROOT
}

convert() { run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --esp-size 64 --skip-verify --yes "${@:4}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB" "$@"; }
made() { basename "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*; }
same_tree() { diff -r "$1" "$2" && [ "$(stat -c '%a %u %g' "$1")" = "$(stat -c '%a %u %g' "$2")" ]; }

@test "a Method B run leaves a verified copy of its backup on the converted disk" {
    convert
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    copy="$TARGET/var/backups/$(made)"
    same_tree "$LAMBOOT_BACKUP_ROOT/$(made)" "$copy" || { echo "$output" >&2; return 1; }
    (cd "$copy" && sha256sum -c --quiet SHA256SUMS)
    [ -s "$copy/mbr-raw.bin" ] && [ -s "$copy/partition-table.gpt" ] && [ -s "$copy/fstab.pre-rewrite" ]
    [[ "$output" == *"also on the converted disk, verified: /var/backups/$(made)"* ]]
    [ -z "$(ls -A "$TARGET/var/backups" | grep '^\.lamboot' || true)" ]
}

@test "an interrupted Method B run leaves what it had saved on the disk" {
    mv "$BATS_TEST_TMPDIR/stubs/mount" "$BATS_TEST_TMPDIR/stubs/mount.ok"
    printf '#!/bin/bash\n[[ "$*" != *vdb9* ]] || exit 32\nexec "%s" "$@"\n' "$BATS_TEST_TMPDIR/stubs/mount.ok" > "$BATS_TEST_TMPDIR/stubs/mount"
    chmod +x "$BATS_TEST_TMPDIR/stubs/mount"
    convert
    [ "$status" -ne 0 ]
    [ -s "$TARGET/var/backups/$(made)/mbr-raw.bin" ] || { echo "$output" >&2; return 1; }
    [ -e "$TARGET/var/backups/$(made)/phase-4.done" ]
}

@test "a copy that can't be written is said, with the command, and the run exits 2" {
    printf '#!/bin/bash\n[[ "$*" == *lamboot-copy* ]] && exit 1\nexec /usr/bin/cp "$@"\n' > "$BATS_TEST_TMPDIR/stubs/cp"
    chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
    convert
    [ "$status" -eq 2 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"NOT on the converted disk"* ]]
    [[ "$output" == *"sudo mount ${VDB}1 /mnt && sudo mkdir -p /mnt/var/backups && sudo cp -a $LAMBOOT_BACKUP_ROOT/$(made) /mnt/var/backups/"* ]]
}

@test "a separate /var that isn't mounted counts as no copy" {
    printf 'UUID=dead-beef /var ext4 defaults 0 2\n' >> "$LG_TARGET_TREE/etc/fstab"
    export STUB_BLKID_UUID_FAIL=dead-beef
    convert
    [ "$status" -eq 2 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"/var is a filesystem of its own"* ]]
}

# The live system restarted: its /var/backups is empty and the disk has the copy.
restarted() {
    convert
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    name=$(made)
    mkdir -p "$BATS_TEST_TMPDIR/diskfs/var/backups"
    cp -a "$LAMBOOT_BACKUP_ROOT/$name" "$BATS_TEST_TMPDIR/diskfs/var/backups/"
    rm -rf "$LAMBOOT_BACKUP_ROOT"/lamboot-* "$TARGET"
    export LG_TARGET_TREE_OLD="$LG_TARGET_TREE"
    cp -a "$LG_TARGET_TREE/." "$BATS_TEST_TMPDIR/diskfs/"
    export LG_TARGET_TREE="$BATS_TEST_TMPDIR/diskfs" STUB_PTTYPE=gpt STUB_PTTYPE_vdb=gpt STUB_DISKS="$VDB disk"
    mv "$BATS_TEST_TMPDIR/stubs/blkid" "$BATS_TEST_TMPDIR/stubs/blkid.ok"
    printf '#!/bin/bash\n[[ "$1" != -U ]] || { echo "%s"; exit 0; }\nexec "%s" "$@"\n' "${VDB}1" "$BATS_TEST_TMPDIR/stubs/blkid.ok" > "$BATS_TEST_TMPDIR/stubs/blkid"
    chmod +x "$BATS_TEST_TMPDIR/stubs/blkid"
}

@test "rollback from restarted live media finds the copy on the disk" {
    restarted
    migrate_run_stdin "rollback" rollback
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"found the backup on $VDB"* && "$output" == *"Rollback complete"* ]] || { echo "$output" >&2; return 1; }
    cmp -n 1048576 "$VDB" "$LAMBOOT_BACKUP_ROOT/$name/mbr-raw.bin"
}

@test "the printed --backup-dir works after the restart too" {
    restarted
    migrate_run_stdin "rollback" rollback --disk "$VDB" --backup-dir "$LAMBOOT_BACKUP_ROOT/$name"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
}

@test "status with --disk names the copy and writes nothing here" {
    restarted
    migrate_run status --disk "$VDB"
    [[ "$output" == *"to-uefi backup on $VDB: $name"* ]] || { echo "$output" >&2; return 1; }
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT" | grep lamboot || true)" ]
}

@test "the converted system finds its copy when it calls the disk by another name" {
    restarted
    cp -a "$BATS_TEST_TMPDIR/diskfs/var/backups/$name" "$LAMBOOT_BACKUP_ROOT/"
    cp "$VDB" "$BATS_TEST_TMPDIR/dev/sda"
    rm "$VDB"
    export STUB_DISKS="$BATS_TEST_TMPDIR/dev/sda disk" STUB_SIZE_sda=3145728
    run bash -c 'source "$1"; _is_block_device() { [[ -e "$1" ]]; }; migrate_backup_for ""; printf " "; OPT_DISK=""; rollback_resolve_disk "$2" && printf "%s" "$ROLLBACK_DISK"' _ "$MIG_TOOL" "$LAMBOOT_BACKUP_ROOT/$name"
    [ "$output" = "$LAMBOOT_BACKUP_ROOT/$name $BATS_TEST_TMPDIR/dev/sda" ] || { echo "$output" >&2; return 1; }
}

@test "a Method B run is not resumed from the system it converted" {
    convert
    [ "$status" -eq 0 ]
    export STUB_PTTYPE=gpt STUB_PTTYPE_vdb=gpt STUB_BACKING_DISKS="$VDB"
    migrate_run_stdin "resume" to-uefi --stage nvram --backup-dir "$LAMBOOT_BACKUP_ROOT/$(made)"
    [ "$status" -eq 4 ] && [[ "$output" == *"resumed from live media"* ]] || { echo "$output" >&2; return 1; }
}

@test "a probe mount left by a refusal is unmounted at exit" {
    printf '#!/bin/bash\n[[ "${*: -1}" == */bios-probe.x ]]\n' > "$BATS_TEST_TMPDIR/stubs/mountpoint"
    chmod +x "$BATS_TEST_TMPDIR/stubs/mountpoint"
    run bash -c 'source "$1"; LAMBOOT_SESSION_TMP="$2"; mkdir -p "$2/bios-probe.x"; migrate_unmount_probes' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/session"
    grep -qF "umount $BATS_TEST_TMPDIR/session/bios-probe.x" "$STUB_LOG"
}

backup_list() { run bash -c 'bash "$1" "$2" list "${@:3}" <&-' _ "$MIG_HARNESS/as-root.sh" "${MIG_TOOL%-migrate}-backup" "$@"; }

@test "lamboot-backup list on live media shows the copy on the converted disk" {
    restarted
    export STUB_ROOT_FSTYPE=overlay
    : > "$STUB_LOG"
    backup_list
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [ "$(grep -c "${name#lamboot-migrate-}" <<<"$output")" -eq 1 ] || { echo "$output" >&2; return 1; }
    grep "${name#lamboot-migrate-}" <<<"$output" | grep -q "copy on $VDB"
    grep -q '^mount -o ro,noload ' "$STUB_LOG"
    [ "$(grep -c '^mount ' "$STUB_LOG")" -eq "$(grep -c '^umount ' "$STUB_LOG")" ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT" | grep lamboot-migrate || true)" ]
}

@test "lamboot-backup list shows a run that is here once, not its copy too" {
    restarted
    export STUB_ROOT_FSTYPE=overlay
    cp -a "$BATS_TEST_TMPDIR/diskfs/var/backups/$name" "$LAMBOOT_BACKUP_ROOT/"
    backup_list
    [ "$(grep -c "${name#lamboot-migrate-}" <<<"$output")" -eq 1 ] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"copy on"* ]]
}

@test "lamboot-backup list in a container isn't on live media, whose root is an overlay too" {
    restarted
    export STUB_ROOT_FSTYPE=overlay
    local mark
    for mark in run/.containerenv .dockerenv run/systemd/container; do
        mkdir -p "$(dirname "$LAMBOOT_ETC_ROOT/$mark")"
        : > "$LAMBOOT_ETC_ROOT/$mark"
        : > "$STUB_LOG"
        backup_list
        [ "$status" -eq 0 ]
        [[ "$output" != *"live media"* ]]
        ! grep -q '^mount ' "$STUB_LOG" || { echo "$mark: $(cat "$STUB_LOG")"; return 1; }
        rm "$LAMBOOT_ETC_ROOT/$mark"
    done
}

@test "lamboot-backup list mounts nothing on an installed system" {
    restarted
    : > "$STUB_LOG"
    backup_list
    [ "$status" -eq 0 ]
    ! grep -q '^mount ' "$STUB_LOG"
}
