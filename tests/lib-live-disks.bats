#!/usr/bin/env bats
# Which disks the running system is on, for a btrfs root and for live systems.
# The stand-ins print what findmnt, lsblk, losetup and sysfs print on Fedora 45
# (installed) and on the Fedora Workstation 43 live image.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    T="$BATS_TEST_TMPDIR/sys"
    export LAMBOOT_ETC_ROOT="$T"
    mkdir -p "$T/dev" "$T/lsblk" "$T/sys/fs/btrfs/features" "$T/sys/dev/block"
    : > "$T/table"; : > "$T/losetup"; : > "$T/options"
    # findmnt: T/table holds "TARGET MAJ:MIN FSTYPE SOURCE"; --target picks the
    # longest mount point above the path.
    lbt_stub findmnt "T='$T'"'
cols=""; want=""; prev=""
for a in "$@"; do
    case "$prev" in -o) cols="$a" ;; --target) want="$a" ;; esac
    prev="$a"
done
if [[ "$cols" == OPTIONS ]]; then cat "$T/options"; exit 0; fi
if [[ -n "$want" ]]; then
    row=$(awk -v p="$want" "{ t = \$1; if (p == t || t == \"/\" || index(p, t \"/\") == 1) if (length(t) > n) { n = length(t); r = \$0 } } END { print r }" "$T/table")
else
    row=$(cat "$T/table")
fi
[[ -n "$row" ]] || exit 1
case "$cols" in
    SOURCE) awk "{ print \$4 }" <<< "$row" ;;
    FSTYPE) awk "{ print \$3 }" <<< "$row" ;;
    *) printf "%s\n" "$row" ;;
esac'
    lbt_stub lsblk "T='$T'"'; f="$T/lsblk/${*: -1}"; f="$T/lsblk/$(basename "${*: -1}")"; [[ -f "$f" ]] || exit 32; cat "$f"'
    lbt_stub losetup "cat '$T/losetup'"
}

# dev NAME LINES...: a device node and what `lsblk -snlpo NAME,TYPE` prints.
dev() {
    local n="$1"; shift
    : > "$T/dev/$n"
    printf '%s\n' "$@" > "$T/lsblk/$n"
}
disk() { dev "$1" "/dev/$1 disk"; }
part() { dev "$1$2" "/dev/$1$2 part" "/dev/$1  disk"; }
row() { printf '%s\n' "$*" >> "$T/table"; }
btrfs_fs() {
    local d="$T/sys/fs/btrfs/385bcf39-c3eb-4327-9c9f-ee5cde8692fa/devices" m
    mkdir -p "$d"
    for m in "$@"; do : > "$d/$m"; done
}

fedora_installed() {
    disk sda; part sda 2
    row / 0:35 btrfs "$T/dev/sda2[/root]"
    btrfs_fs sda2
}

# The live image: / is an overlay, the image a loop over a file on the CD.
fedora_live() {
    disk sda; part sda 2
    dev sr0 "/dev/sr0 rom"
    dev loop0 "/dev/loop0 loop"
    mkdir -p "$T/run/rootfsbase" "$T/run/overlayfs"
    row / 0:34 overlay LiveOS_rootfs
    row /run 0:27 tmpfs tmpfs
    row /run/initramfs/live 11:0 iso9660 "$T/dev/sr0"
    row /run/rootfsbase 7:0 erofs "$T/dev/loop0"
    printf '/dev/loop0       11:0\n' > "$T/losetup"
    echo "rw,relatime,seclabel,lowerdir=/run/rootfsbase,upperdir=/run/overlayfs,workdir=/run/ovlwork,uuid=on" > "$T/options"
}

@test "a btrfs subvolume root is matched to its disk" {
    fedora_installed
    run mount_source_of /
    [ "$output" = "$T/dev/sda2" ]
    run disk_backs_path /dev/sda /
    [ "$status" -eq 0 ]
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 1 ]
}

@test "a btrfs on two devices is on both disks" {
    fedora_installed
    disk sdb
    btrfs_fs sdb
    run mount_disks /
    [ "${lines[0]}" = /dev/sda ]
    [ "${lines[1]}" = /dev/sdb ]
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 0 ]
}

@test "btrfs members under device-mapper are found by kernel name" {
    disk sda; disk sdb
    dev dm-0 "/dev/mapper/a crypt" "/dev/sda2 part" "/dev/sda disk"
    dev dm-1 "/dev/mapper/b crypt" "/dev/sdb1 part" "/dev/sdb disk"
    ln -s dm-0 "$T/dev/a"
    cp "$T/lsblk/dm-0" "$T/lsblk/a"
    row / 0:35 btrfs "$T/dev/a[/root]"
    btrfs_fs dm-0 dm-1
    run mount_disks /
    [ "${lines[0]}" = /dev/sda ]
    [ "${lines[1]}" = /dev/sdb ]
}

@test "btrfs members that can't be read are can't tell" {
    fedora_installed
    rm -rf "$T/sys/fs/btrfs"
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 2 ]
}

@test "a ZFS root is still can't tell" {
    row / 0:40 zfs rpool/ROOT/debian
    run disk_backs_path /dev/sda /
    [ "$status" -eq 2 ]
}

@test "Fedora live from a CD: no disk, so the installed system's disk isn't it" {
    fedora_live
    run live_system_disks
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    run disk_backs_path /dev/sda /
    [ "$status" -eq 1 ]
}

@test "a live USB stick is part of the running system" {
    fedora_live
    disk sdb; part sdb 1
    rm "$T/table"
    row / 0:34 overlay LiveOS_rootfs
    row /run/initramfs/live 8:17 iso9660 "$T/dev/sdb1"
    printf '/dev/loop0 8:17\n' > "$T/losetup"
    run disk_backs_path /dev/sdb /
    [ "$status" -eq 0 ]
    run disk_backs_path /dev/sda /
    [ "$status" -eq 1 ]
}

@test "a writable overlay on another disk makes that disk part of the system" {
    fedora_live
    row /run/overlayfs 8:2 ext4 "$T/dev/sda2"
    run disk_backs_path /dev/sda /
    [ "$status" -eq 0 ]
}

@test "a system copied to memory is on no disk" {
    disk sda
    dev loop0 "/dev/loop0 loop"
    mkdir -p "$T/run/rootfsbase"
    row / 0:34 overlay LiveOS_rootfs
    row /run 0:27 tmpfs tmpfs
    row /run/rootfsbase 7:0 erofs "$T/dev/loop0"
    printf '/dev/loop0 0:27\n' > "$T/losetup"
    echo "rw,lowerdir=/run/rootfsbase" > "$T/options"
    run live_system_disks
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a live system whose medium can't be identified is refused" {
    disk sda
    row / 0:34 overlay overlay
    echo "rw,lowerdir=/gone,upperdir=/gone/upper" > "$T/options"
    run disk_backs_path /dev/sda /
    [ "$status" -eq 2 ]
}

@test "a snap's loop file in the running root doesn't count" {
    fedora_live
    printf '/dev/loop0 11:0\n/dev/loop1 0:34\n' > "$T/losetup"
    run live_system_disks
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "a device-mapper root over loop devices is a live system" {
    dev sr0 "/dev/sr0 rom"
    dev live-rw "/dev/mapper/live-rw dm" "/dev/loop1 loop" "/dev/loop2 loop"
    row / 253:0 ext4 "$T/dev/live-rw"
    row /run/initramfs/live 11:0 iso9660 "$T/dev/sr0"
    printf '/dev/loop1 11:0\n' > "$T/losetup"
    run disk_backs_path /dev/sda /
    [ "$status" -eq 1 ]
}

@test "a writable layer findmnt can't show counts every unseen filesystem" {
    fedora_live
    disk sdc; part sdc 1
    mkdir -p "$T/sys/fs/ext4/sdc1" "$T/sys/fs/ext4/features"
    echo "rw,lowerdir=/run/rootfsbase,upperdir=/cow/upper" > "$T/options"
    run disk_backs_path /dev/sdc /
    [ "$status" -eq 0 ]
}

@test "a container's overlay root is not a live system: can't tell" {
    fedora_live
    mkdir -p "$T/run"
    : > "$T/run/.containerenv"
    run disk_backs_path /dev/sda /
    [ "$status" -eq 2 ]
}
