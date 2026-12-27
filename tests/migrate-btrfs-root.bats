#!/usr/bin/env bats
# Method B on a btrfs root that lives in a subvolume: the subvolume the fstab
# names for /, else the default one.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    FS="$BATS_TEST_TMPDIR/btrfs"
    mkdir -p "$FS/default"
    export LG_BTRFS="$FS" STUB_FSTYPE=btrfs STUB_PARTS="$VDB 0\n${VDB}1 1" STUB_SIZE_vdb=3145728
    export STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    : > "$BATS_TEST_TMPDIR/dev/live"; : > "${VDB}1"
    export STUB_UUID_vdb1=1111-2222
    lg_grub_disk "$VDB"
    cat > "$BATS_TEST_TMPDIR/stubs/mount" <<'MOUNT'
#!/bin/bash
printf '%s\n' "mount $*" >> "$STUB_LOG"
dst="${*: -1}"; opt=""
prev=""
for a in "$@"; do [[ "$prev" == -o ]] && opt="$a"; prev="$a"; done
[[ "$dst" == */lamboot-target || "$opt" == ro* ]] || exit 0
from="$LG_BTRFS/default"
for o in ${opt//,/ }; do
    case "$o" in subvol=*) from="$LG_BTRFS/${o#subvol=}" ;; subvolid=*) from="$LG_BTRFS/id-${o#subvolid=}" ;; esac
done
[[ -d "$from" ]] || exit 32
[[ -d "$dst" ]] && cp -a "$from/." "$dst/"
exit 0
MOUNT
    cat > "$BATS_TEST_TMPDIR/stubs/umount" <<'UMOUNT'
#!/bin/bash
printf '%s\n' "umount $*" >> "$STUB_LOG"
d="${*: -1}"
[[ "$d" == "$BATS_TEST_TMPDIR"/* || "$d" == "$TMPDIR"/* ]] && [[ -d "$d" ]] && find "$d" -mindepth 1 -delete
exit 0
UMOUNT
    chmod +x "$BATS_TEST_TMPDIR/stubs/mount" "$BATS_TEST_TMPDIR/stubs/umount"
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# system DIR FSTAB_OPTIONS: a root filesystem in DIR whose fstab mounts / so.
system() {
    mkdir -p "$1/etc" "$1/usr/sbin" "$1/usr/bin" "$1/usr/lib/grub/i386-pc"
    : > "$1/usr/bin/apt-get"; chmod +x "$1/usr/bin/apt-get"
    printf 'ID=debian\n' > "$1/etc/os-release"
    printf 'UUID=1111-2222 / btrfs %s 0 0\n' "$2" > "$1/etc/fstab"
    : > "$1/usr/lib/grub/i386-pc/normal.mod"
    printf '#!/bin/sh\n' > "$1/usr/sbin/grub-install"; chmod +x "$1/usr/sbin/grub-install"
}
# toplevel NAME OPTIONS: the default subvolume is the top level, the root below it.
toplevel() { system "$FS/$1" "$2"; mkdir -p "$FS/default/$1/etc"; cp "$FS/$1/etc/fstab" "$FS/default/$1/etc/"; }

preflight() { migrate_run preflight --method B --disk "$VDB" --esp-size 64; }

kept() { [ "$status" -eq 0 ] && [[ "$output" == *"Legacy BIOS boot is kept"* ]] || { echo "$output" >&2; cat "$STUB_LOG" >&2; return 1; }; }

@test "a root named by subvol= under a top-level default is mounted as that subvolume" {
    toplevel root 'subvol=root,compress=zstd'
    preflight
    kept
    grep -q '^mount -o ro,subvol=root ' "$STUB_LOG"
    mc_assert_nothing_written
}

@test "subvol= with a leading slash is the same subvolume" {
    toplevel @ 'subvol=/@'
    preflight
    kept
}

@test "a root named by subvolid= is mounted by that id" {
    system "$FS/id-256" 'subvolid=256'
    mkdir -p "$FS/default/@/etc"; cp "$FS/id-256/etc/fstab" "$FS/default/@/etc/"
    preflight
    kept
    grep -q '^mount -o ro,subvolid=256 ' "$STUB_LOG"
}

@test "with no subvol option the default subvolume is the root, as on openSUSE" {
    system "$FS/default" 'defaults'
    preflight
    kept
    ! grep -q 'subvol' "$STUB_LOG"
}

@test "subvolumes whose fstab files name different roots are refused with nothing written" {
    toplevel root 'subvol=root'
    mkdir -p "$FS/default/old/etc"
    printf 'UUID=1 / btrfs subvol=old 0 0\n' > "$FS/default/old/etc/fstab"
    preflight
    [ "$status" -ne 0 ]
    [[ "$output" == *"name no single subvolume"* ]]
    mc_assert_nothing_written
}

@test "a subvolume layout with no name and no default is refused by the conversion itself" {
    toplevel root 'defaults'
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --esp-size 64 --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    [ "$status" -eq 4 ]
    ! grep -q '^sgdisk --mbrtogpt' "$STUB_LOG"
}

@test "--bootloader lamboot is not refused for a root in a subvolume" {
    toplevel root 'subvol=root'
    for d in "$FS/root"; do
        printf '#!/bin/sh\n' > "$d/usr/sbin/lamboot-install"; mkdir -p "$d/usr/bin" "$d/usr/share/lamboot/EFI/LamBoot"
        mv "$d/usr/sbin/lamboot-install" "$d/usr/bin/"; chmod +x "$d/usr/bin/lamboot-install"
        : > "$d/usr/share/lamboot/EFI/LamBoot/lambootx64.efi"
    done
    migrate_run preflight --method B --disk "$VDB" --esp-size 64 --bootloader lamboot
    kept
}

@test "the conversion mounts the root as the subvolume preflight found" {
    toplevel root 'subvol=root'
    run bash -c 'bash "$1" "$2" to-uefi --method B --disk "$3" --esp-size 64 --skip-verify --yes <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$VDB"
    grep -q '^mount -o subvol=root [^ ]* [^ ]*/mnt/lamboot-target$' "$STUB_LOG" || { echo "$output" >&2; grep '^mount' "$STUB_LOG" >&2; return 1; }
}

@test "the fstab's other subvolumes are mounted as themselves, /boot/grub2 included" {
    root="$BATS_TEST_TMPDIR/target"
    mkdir -p "$root/etc"
    printf 'UUID=1 / btrfs subvol=@ 0 0\nUUID=1 /boot/grub2/i386-pc btrfs rw,subvol=@/boot/grub2/i386-pc 0 0\n' > "$root/etc/fstab"
    run bash -c 'source "$1"; LAMBOOT_TARGET_ROOT="$2"
        resolve_fstab_spec_for_mountpoint() { printf /dev/x; }
        mount_target_separate_filesystems' _ "$MIG_TOOL" "$root" </dev/null
    grep -q "^mount -o subvol=@/boot/grub2/i386-pc /dev/x $root/boot/grub2/i386-pc\$" "$STUB_LOG" || { cat "$STUB_LOG" >&2; return 1; }
}

@test "the offline tools mount a btrfs root the same way" {
    toplevel root 'subvol=root'
    run bash -c 'source "$1"; d="$2"; mkdir -p "$d"
        lamboot_mount_root /dev/x "$d" ro btrfs && printf "%s" "$LAMBOOT_ROOT_SUBVOL"' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR/mnt"
    [ "$status" -eq 0 ] && [[ "$output" == *"subvol=root"* ]] || { echo "$output" >&2; return 1; }
    grep -q 'lamboot_mount_root "\$part"' "$MIG_REPO/lib/lamboot-toolkit-lib.sh"
}
