#!/usr/bin/env bats
# An MBR PARTUUID stops matching when the disk becomes GPT. The conversion
# rewrites every place that names one, and rollback puts the old names back.
# Real sfdisk, sgdisk and partx on an image file.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    # sgdisk, sfdisk and partx live in the sbin directories.
    export PATH="$PATH:/usr/sbin:/sbin"
    rm "$BATS_TEST_TMPDIR/stubs/sgdisk" "$BATS_TEST_TMPDIR/stubs/sfdisk" "$BATS_TEST_TMPDIR/stubs/partx"
    DISK="$BATS_TEST_TMPDIR/dev/vdb"
    truncate -s 64M "$DISK"
    printf 'label: dos\nlabel-id: 0xa1b2c3d4\nstart=2048, size=40960, type=83\nstart=43008, size=40960, type=82\n' \
        | /sbin/sfdisk -q "$DISK" >/dev/null
    S="$LAMBOOT_ETC_ROOT"
    mkdir -p "$S/etc/default" "$S/etc/kernel" "$S/etc/initramfs-tools/conf.d" "$S/boot/loader/entries" "$S/usr/sbin"
    printf 'PARTUUID=a1b2c3d4-01 / ext4 defaults 0 1\n  PARTUUID=A1B2C3D4-02 none swap sw 0 0\n' > "$S/etc/fstab"
    printf 'GRUB_CMDLINE_LINUX="root=PARTUUID=a1b2c3d4-01 quiet"\n' > "$S/etc/default/grub"
    printf 'root=PARTUUID=a1b2c3d4-01 ro\n' > "$S/etc/kernel/cmdline"
    printf 'options root=PARTUUID=a1b2c3d4-01 resume=/dev/disk/by-partuuid/a1b2c3d4-02\n' > "$S/boot/loader/entries/x.conf"
    printf 'cr PARTUUID=a1b2c3d4-02 none luks\n' > "$S/etc/crypttab"
    printf 'RESUME=PARTUUID=a1b2c3d4-02\n' > "$S/etc/initramfs-tools/conf.d/resume"
    printf 'linux /vmlinuz root=PARTUUID=a1b2c3d4-01\n' > "$S/boot/grub/grub.cfg"
    printf 'root=PARTUUID=a1b2c3d4-01\n' > "$S/etc/default/grub.bak"
    printf '#!/bin/sh\necho "update-initramfs $*" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/update-initramfs"
    chmod +x "$BATS_TEST_TMPDIR/stubs/update-initramfs"
    mkdir -p "$BATS_TEST_TMPDIR/bk"
    cp -a "$S/." "$BATS_TEST_TMPDIR/orig"
}

# lib CODE: run CODE with the tool's functions, the image as the target disk.
lib() {
    run bash -c '
        source "$1"; OPT_DISK="$2"; OPT_BACKUP_DIR="$3"; OPT_METHOD=A; ROLLBACK_SYSTEM=running
        device_tag() { [[ "$2" == UUID ]] && printf "fs-%s\n" "${1##*p}"; }
        partition_name() { printf -v "$3" "p%s" "$2"; }
        eval "$4"' _ "$MIG_TOOL" "$DISK" "$BATS_TEST_TMPDIR/bk" "$1"
}

convert() {
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    [ "$status" -eq 0 ]
    /usr/sbin/sgdisk --mbrtogpt "$DISK" >/dev/null 2>&1 || sgdisk --mbrtogpt "$DISK" >/dev/null
    export STUB_PTTYPE=gpt
    lib 'partuuid_rewrite'
    echo "$output"
    [ "$status" -eq 0 ]
    new1=$(partx -g -r -o UUID --nr 1 "$DISK")
    new2=$(partx -g -r -o UUID --nr 2 "$DISK")
}

@test "preflight lists the files that name a partition by PARTUUID" {
    lib 'guard_partuuid_references A'
    [ "$status" -eq 0 ]
    for f in /etc/fstab /etc/default/grub /etc/crypttab /etc/kernel/cmdline /boot/loader/entries/x.conf /boot/grub/grub.cfg; do
        [[ "$output" == *"$f"* ]]
    done
    [[ "$output" != *"grub.bak"* ]]
}

@test "preflight refuses a PARTUUID that it cannot rewrite" {
    printf 'boot=/dev/vda\nappend="root=PARTUUID=a1b2c3d4-01"\n' > "$S/etc/lilo.conf"
    lib 'guard_partuuid_references A'
    [ "$status" -eq 4 ]
    [[ "$output" == *"lilo.conf"* ]]
}

@test "the conversion rewrites every name to what identifies the partition" {
    convert
    grep -q '^UUID=fs-1 / ext4' "$S/etc/fstab"
    grep -q '^  UUID=fs-2 none swap' "$S/etc/fstab"
    grep -q '^cr UUID=fs-2 none luks' "$S/etc/crypttab"
    grep -q "root=PARTUUID=$new1 quiet" "$S/etc/default/grub"
    grep -q "root=PARTUUID=$new1 ro" "$S/etc/kernel/cmdline"
    grep -q "by-partuuid/$new2" "$S/boot/loader/entries/x.conf"
    grep -q "root=PARTUUID=$new1" "$S/boot/grub/grub.cfg"
    grep -q "RESUME=PARTUUID=$new2" "$S/etc/initramfs-tools/conf.d/resume"
    ! grep -rqi a1b2c3d4-0 "$S/etc/fstab" "$S/etc/default/grub" "$S/boot"
    grep -q a1b2c3d4 "$S/etc/default/grub.bak"
    grep -q '^update-initramfs -u -k all' "$STUB_LOG"
}

@test "rollback puts the old names back, also in a file that changed since" {
    convert
    printf 'options added-later\n' >> "$S/boot/loader/entries/x.conf"
    lib 'partuuid_restore "$OPT_BACKUP_DIR"'
    [ "$status" -eq 0 ]
    for f in etc/fstab etc/default/grub etc/crypttab etc/kernel/cmdline boot/grub/grub.cfg etc/initramfs-tools/conf.d/resume; do
        cmp "$S/$f" "$BATS_TEST_TMPDIR/orig/$f"
    done
    grep -q 'root=PARTUUID=a1b2c3d4-01 resume=/dev/disk/by-partuuid/a1b2c3d4-02' "$S/boot/loader/entries/x.conf"
    grep -q added-later "$S/boot/loader/entries/x.conf"
}

# ── a run stopped part way ───────────────────────────────────────────────

same_as_original() {
    local f
    for f in etc/fstab etc/default/grub etc/crypttab etc/kernel/cmdline boot/loader/entries/x.conf boot/grub/grub.cfg etc/initramfs-tools/conf.d/resume; do
        cmp "$S/$f" "$BATS_TEST_TMPDIR/orig/$f" || return 1
    done
}

# interrupted_convert N: convert, stopping at the Nth file replacement.
interrupted_convert() {
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    sgdisk --mbrtogpt "$DISK" >/dev/null
    export STUB_PTTYPE=gpt
    lib 'n=0; replace_file_atomically() { n=$((n + 1)); [ $n -lt '"$1"' ] || exit 9; cat -- "$1" > "$2"; }; partuuid_rewrite'
    [ "$status" -eq 9 ]
}

@test "a rewrite stopped part way is finished by resuming, and rolls back to the originals" {
    interrupted_convert 3
    lib 'partuuid_rewrite'
    [ "$status" -eq 0 ]
    ! grep -rqi a1b2c3d4-0 "$S/etc/fstab" "$S/etc/default/grub" "$S/etc/crypttab" "$S/boot"
    lib 'partuuid_restore "$OPT_BACKUP_DIR"'
    [ "$status" -eq 0 ]
    same_as_original
}

@test "a rewrite stopped part way rolls back to the originals without resuming" {
    interrupted_convert 3
    lib 'partuuid_restore "$OPT_BACKUP_DIR"'
    [ "$status" -eq 0 ]
    same_as_original
}

@test "an initramfs that wasn't rebuilt is rebuilt by resuming" {
    printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/stubs/update-initramfs"
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    sgdisk --mbrtogpt "$DISK" >/dev/null
    export STUB_PTTYPE=gpt
    lib 'partuuid_rewrite'
    [ "$status" -ne 0 ]
    printf '#!/bin/sh\necho "update-initramfs $*" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/update-initramfs"
    lib 'partuuid_rewrite'
    [ "$status" -eq 0 ]
    grep -q '^update-initramfs -u -k all' "$STUB_LOG"
}

@test "resuming with a /boot named by PARTUUID and not mounted stops" {
    printf 'PARTUUID=a1b2c3d4-02 /boot ext4 defaults 0 2\n' >> "$S/etc/fstab"
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    sgdisk --mbrtogpt "$DISK" >/dev/null
    export STUB_PTTYPE=gpt
    lib 'partuuid_rewrite'
    [ "$status" -ne 0 ]
    [[ "$output" == *"/boot isn't mounted"* ]]
}

# ── Method B ─────────────────────────────────────────────────────────────

@test "Method B finds the target's /boot by the PARTUUID it had before the conversion" {
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    sgdisk --mbrtogpt "$DISK" >/dev/null
    new=$(partx -g -r -o UUID --nr 2 "$DISK")
    printf 'PARTUUID=a1b2c3d4-02 /boot ext4 defaults 0 2\n' > "$BATS_TEST_TMPDIR/fstab.b"
    export NEW="$new"
    lib 'blkid() { [[ "$*" == "-t PARTUUID=$NEW -o device" ]] && echo /dev/stub2; }; _is_block_device() { true; }; lsblk() { echo /dev/stub2; }
        resolve_fstab_spec_for_mountpoint "'"$BATS_TEST_TMPDIR"'/fstab.b" /boot'
    [ "$status" -eq 0 ]
    [ "$output" = /dev/stub2 ]
}

@test "Method B rewrites the names in the mounted target, not in this system" {
    T="$BATS_TEST_TMPDIR/target"
    mkdir -p "$T"
    cp -a "$S/etc" "$S/boot" "$S/usr" "$T/"
    # The target has its own initramfs tool.
    mkdir -p "$T/usr/sbin" && cp "$BATS_TEST_TMPDIR/stubs/update-initramfs" "$T/usr/sbin/"
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    sgdisk --mbrtogpt "$DISK" >/dev/null
    export STUB_PTTYPE=gpt T
    lib 'OPT_METHOD=B; LAMBOOT_TARGET_ROOT="$T"; target_run() { "$@"; }; partuuid_rewrite'
    [ "$status" -eq 0 ]
    same_as_original
    ! grep -qi a1b2c3d4-0 "$T/etc/fstab"
}

# ── what can't be read refuses ───────────────────────────────────────────

broken_partx() { printf '#!/bin/bash\nexit 1\n' > "$BATS_TEST_TMPDIR/stubs/partx"; chmod +x "$BATS_TEST_TMPDIR/stubs/partx"; }

@test "preflight refuses when the partitions of the disk can't be listed" {
    broken_partx
    lib 'guard_partuuid_references A'
    [ "$status" -eq 4 ]
}

@test "Method B preflight refuses when the target can't be mounted, and reads nothing of this system" {
    lib 'bios_probe_target_root() { return 1; }; guard_partuuid_references B'
    [ "$status" -eq 4 ]
    [[ "$output" != *"/etc/fstab"* ]]
}

@test "Method B preflight refuses when the target's /boot can't be mounted" {
    T="$BATS_TEST_TMPDIR/target"; mkdir -p "$T/etc"
    printf 'PARTUUID=a1b2c3d4-02 /boot ext4 defaults 0 2\n' > "$T/etc/fstab"
    export T
    lib 'bios_probe_target_root() { printf -v "$1" %s "$T"; }; resolve_fstab_spec_for_mountpoint() { return 1; }; umount() { :; }; guard_partuuid_references B'
    [ "$status" -eq 4 ]
    [[ "$output" == *"/boot couldn't be mounted"* ]]
}

@test "a new table that can't be read after the conversion stops the run" {
    lib 'partuuid_save "$OPT_BACKUP_DIR"'
    broken_partx
    export STUB_PTTYPE=gpt
    lib 'partuuid_rewrite'
    [ "$status" -ne 0 ]
    [[ "$output" == *"don't reboot"* ]]
}
