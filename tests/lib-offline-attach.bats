#!/usr/bin/env bats
# offline_setup and offline_target_check: what is attached and mounted, in which
# mode, and nothing at all under --dry-run. Every host command is a stub that
# logs its arguments; no loop device, mount or root is involved.

load support/helpers

setup() {
    lbt_isolate_env
    LOG="$BATS_TEST_TMPDIR/host.log"
    : > "$LOG"
    IMG="$BATS_TEST_TMPDIR/disk.img"
    : > "$IMG"
    export LOG IMG
    lbt_stub losetup 'echo "losetup $*" >> "$LOG"; case "$*" in *--detach*) ;; *) echo /dev/loop99 ;; esac'
    lbt_stub partprobe 'echo "partprobe $*" >> "$LOG"'
    lbt_stub sleep 'exit 0'
    lbt_stub sync 'echo "sync $*" >> "$LOG"'
    lbt_stub file 'echo "DOS/MBR boot sector"'
    lbt_stub lsblk 'printf "%s\n" "/dev/loop99 " "/dev/loop99p1 vfat" "/dev/loop99p2 ext4"'
    lbt_stub mount 'echo "mount $*" >> "$LOG"; mp="${@: -1}"; case "$*" in *loop99p1*) mkdir -p "$mp/EFI" ;; *) mkdir -p "$mp/etc"; : > "$mp/etc/os-release" ;; esac'
    lbt_stub umount 'echo "umount $*" >> "$LOG"'
    lbt_stub qemu-nbd 'echo "qemu-nbd $*" >> "$LOG"'
}

# The library with the root check and the block-device test replaced.
load_offline_lib() {
    lbt_load_lib
    require_root() { :; }
    _offline_is_block() { [[ "$1" == /dev/loop99* ]]; }
}

@test "the default mode attaches read-only and mounts read-only, as before" {
    load_offline_lib
    offline_setup "$IMG"
    grep -q 'losetup --find --show --read-only --partscan' "$LOG"
    grep -q 'mount -o ro /dev/loop99p1' "$LOG"
    grep -q 'mount -o ro /dev/loop99p2' "$LOG"
    [ "$LAMBOOT_OFFLINE_ACTIVE" -eq 1 ]
    [ -d "$LAMBOOT_OFFLINE_ESP/EFI" ]
    offline_teardown
}

@test "the devices the ESP and the root were mounted from are published, and cleared at teardown" {
    load_offline_lib
    offline_setup "$IMG"
    [ "$LAMBOOT_OFFLINE_ESP_DEV" = "/dev/loop99p1" ]
    [ "$LAMBOOT_OFFLINE_ROOT_DEV" = "/dev/loop99p2" ]
    offline_teardown
    [ -z "$LAMBOOT_OFFLINE_ESP_DEV" ] && [ -z "$LAMBOOT_OFFLINE_ROOT_DEV" ]
}

@test "rw attaches the image writable and mounts the ESP and the root read-write" {
    load_offline_lib
    offline_setup "$IMG" rw
    grep -q '^losetup --find --show --partscan' "$LOG"
    run grep -q -- '--read-only' "$LOG"
    [ "$status" -ne 0 ]
    grep -q 'mount -o rw /dev/loop99p1' "$LOG"
    grep -q 'mount -o rw /dev/loop99p2' "$LOG"
    [ "$LAMBOOT_OFFLINE_MODE" = rw ]
    offline_teardown
}

@test "rw-esp mounts only the ESP read-write" {
    load_offline_lib
    offline_setup "$IMG" rw-esp
    grep -q 'mount -o rw /dev/loop99p1' "$LOG"
    grep -q 'mount -o ro /dev/loop99p2' "$LOG"
    offline_teardown
}

@test "a read-write session flushes before the loop device is detached" {
    load_offline_lib
    offline_setup "$IMG" rw
    : > "$LOG"
    offline_teardown
    local s d
    s=$(grep -n '^sync' "$LOG" | head -1 | cut -d: -f1)
    d=$(grep -n 'losetup --detach' "$LOG" | head -1 | cut -d: -f1)
    [ -n "$s" ] && [ -n "$d" ] && [ "$s" -lt "$d" ]
}

@test "an unknown mode is a usage error and attaches nothing" {
    load_offline_lib
    run offline_setup "$IMG" writable
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown mode"* ]]
    [ ! -s "$LOG" ]
}

@test "under --dry-run nothing is attached or mounted: the plan is printed and the run ends with exit 3" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    run offline_setup "$IMG"
    [ "$status" -eq 3 ]
    [[ "$output" == *"DRY-RUN: would attach $IMG read-only"* ]]
    [[ "$output" == *"DRY-RUN: would mount"* ]]
    [ ! -s "$LOG" ]
}

@test "under --dry-run a read-write request is a plan too, and says read-write" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    run offline_setup "$IMG" rw
    [ "$status" -eq 3 ]
    [[ "$output" == *"read-write"* ]]
    [ ! -s "$LOG" ]
}

@test "the dry-run refusal never falls back to the host: the offline state stays inactive" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    run bash -c 'source "$1"; require_root() { :; }; LAMBOOT_DRY_RUN=1; offline_setup "$2"; echo "after=$LAMBOOT_OFFLINE_ACTIVE"' _ "$LBT_LIB" "$IMG"
    [ "$status" -eq 3 ]
    [[ "$output" != *"after="* ]]
}

@test "under --dry-run in inspect mode the image is looked at read-only, the one case that attaches" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    offline_setup "$IMG" inspect 2>/dev/null
    grep -q 'losetup --find --show --read-only --partscan' "$LOG"
    grep -q 'mount -o ro /dev/loop99p1' "$LOG"
    run grep -q 'mount -o rw' "$LOG"
    [ "$status" -ne 0 ]
    offline_teardown
}

@test "a tool declared read-only keeps its read-only view under --dry-run" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    lamboot_declare_readonly
    offline_setup "$IMG" 2>/dev/null
    grep -q 'mount -o ro /dev/loop99p1' "$LOG"
    offline_teardown
}

@test "--suggest-next-command is a read-only answer and keeps its read-only view" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    LAMBOOT_SUGGEST_NEXT=1
    offline_setup "$IMG" 2>/dev/null
    grep -q 'mount -o ro /dev/loop99p1' "$LOG"
    offline_teardown
}

@test "a read-only tool still gets no read-write attach under --dry-run" {
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    lamboot_declare_readonly
    run offline_setup "$IMG" rw
    [ "$status" -eq 3 ]
    [ ! -s "$LOG" ]
}

@test "--json under the dry-run refusal prints one envelope with exit code 3 and the plan on stderr" {
    lbt_require_jq
    load_offline_lib
    LAMBOOT_JSON=1
    LAMBOOT_DRY_RUN=1
    run --separate-stderr offline_setup "$IMG"
    [ "$status" -eq 3 ]
    echo "$output" | jq -e '.exit_code == 3' >/dev/null
    [[ "$stderr" == *"DRY-RUN: would attach"* ]]
}

@test "rw on a block device that holds the running system is refused with exit 4" {
    load_offline_lib
    disk_backs_path() { return 0; }
    run offline_setup /dev/loop99 rw
    [ "$status" -eq 4 ]
    [ ! -s "$LOG" ]
}

@test "rw on a block device whose role can't be determined is refused too" {
    load_offline_lib
    disk_backs_path() { return 2; }
    run offline_setup /dev/loop99 rw
    [ "$status" -eq 4 ]
}

@test "rw on a block device that is not the running system is attached directly, writable" {
    load_offline_lib
    disk_backs_path() { return 1; }
    offline_setup /dev/loop99 rw
    grep -q 'mount -o rw /dev/loop99p1' "$LOG"
    run grep -q '^losetup' "$LOG"
    [ "$status" -ne 0 ]
    offline_teardown
}

@test "a qcow2 image is connected writable in rw mode and read-only otherwise" {
    load_offline_lib
    lbt_stub file 'echo "QEMU QCOW Image (v3)"'
    lbt_stub modprobe 'exit 0'
    require_tool() { :; }
    offline_setup "$IMG" 2>/dev/null || true
    grep -q 'qemu-nbd --connect=/dev/nbd[0-9] --read-only' "$LOG"
    offline_teardown
    : > "$LOG"
    LAMBOOT_OFFLINE_ACTIVE=0
    offline_setup "$IMG" rw 2>/dev/null || true
    grep -q 'qemu-nbd --connect=/dev/nbd[0-9] ' "$LOG"
    run grep -q 'qemu-nbd --connect=/dev/nbd[0-9] --read-only' "$LOG"
    [ "$status" -ne 0 ]
    offline_teardown
}

# ── the offline variables survive being sourced ───────────────────────────

@test "sourcing the library keeps an offline variable the tool set before it" {
    run bash -c 'LAMBOOT_OFFLINE_DISK=/x/disk.img; LAMBOOT_OFFLINE_MOUNT=/x/root; source "$1"; echo "$LAMBOOT_OFFLINE_DISK $LAMBOOT_OFFLINE_MOUNT"' _ "$LBT_LIB"
    [ "$output" = "/x/disk.img /x/root" ]
}

@test "sourcing the library twice doesn't wipe an active offline session" {
    run bash -c 'source "$1"; LAMBOOT_OFFLINE_ACTIVE=1; LAMBOOT_OFFLINE_ROOT=/r; source "$1" 2>/dev/null; echo "$LAMBOOT_OFFLINE_ACTIVE $LAMBOOT_OFFLINE_ROOT"' _ "$LBT_LIB"
    [ "$output" = "1 /r" ]
}

@test "an exported offline variable from the environment is ignored, as it always was" {
    run env LAMBOOT_OFFLINE_DISK=/evil.img LAMBOOT_OFFLINE_ACTIVE=1 LAMBOOT_OFFLINE_ROOT=/evil bash -c 'source "$1"; echo "[$LAMBOOT_OFFLINE_DISK][$LAMBOOT_OFFLINE_ACTIVE][$LAMBOOT_OFFLINE_ROOT]"' _ "$LBT_LIB"
    [ "$output" = "[][0][]" ]
}

@test "a fresh library has every offline variable empty and inactive" {
    run bash -c 'source "$1"; echo "[$LAMBOOT_OFFLINE_DISK][$LAMBOOT_OFFLINE_ACTIVE][$LAMBOOT_OFFLINE_ROOT][$LAMBOOT_OFFLINE_ESP][$LAMBOOT_OFFLINE_MOUNT][$LAMBOOT_OFFLINE_MODE]"' _ "$LBT_LIB"
    [ "$output" = "[][0][][][][]" ]
}

# ── offline_target_check ──────────────────────────────────────────────────

@test "offline_target_check passes a readable image file" {
    lbt_load_lib
    offline_target_check "$IMG"
}

@test "offline_target_check refuses a missing target with exit 4" {
    lbt_load_lib
    run offline_target_check "$BATS_TEST_TMPDIR/none.img"
    [ "$status" -eq 4 ]
    [[ "$output" == *"does not exist"* ]]
}

@test "offline_target_check refuses a directory with exit 4" {
    lbt_load_lib
    run offline_target_check "$BATS_TEST_TMPDIR"
    [ "$status" -eq 4 ]
    [[ "$output" == *"neither a block device nor an image file"* ]]
}

@test "offline_target_check refuses an unreadable image with exit 4 and names the user" {
    [ "$(id -u)" -ne 0 ] || skip "root reads everything"
    lbt_load_lib
    chmod 0000 "$IMG"
    run offline_target_check "$IMG"
    chmod 0600 "$IMG"
    [ "$status" -eq 4 ]
    [[ "$output" == *"can't be read"* ]]
}

@test "offline_target_check refuses an empty argument with exit 4" {
    lbt_load_lib
    run offline_target_check ""
    [ "$status" -eq 4 ]
}

@test "offline_target_check passes a block device (through the seam)" {
    lbt_load_lib
    _offline_is_block() { [[ "$1" == /dev/null ]]; }
    run offline_target_check /dev/null
    [ "$status" -eq 0 ]
}

# An LVM volume gets no partition devices from the kernel: lsblk lists the
# volume alone, and blkid -p finds its partition table.
lvm_stubs() {
    lbt_stub lsblk 'case "$*" in *"-lnpo TYPE"*) echo lvm ;; *loop99*) printf "%s\n" "/dev/loop99 " "/dev/loop99p1 vfat" "/dev/loop99p2 ext4" ;; *) echo "/dev/mapper/vg-disk " ;; esac'
    lbt_stub blkid 'echo gpt'
}

load_lvm_lib() {
    load_offline_lib
    _offline_is_block() { [[ "$1" == /dev/loop99* || "$1" == "$IMG" ]]; }
}

@test "a block device with a partition table and no partition devices is attached through a loop device" {
    lvm_stubs
    load_lvm_lib
    offline_setup "$IMG"
    grep -q "losetup --find --show --read-only --partscan $IMG" "$LOG"
    [ "$LAMBOOT_OFFLINE_ESP_DEV" = /dev/loop99p1 ]
    offline_teardown
    grep -q 'losetup --detach /dev/loop99' "$LOG"
}

@test "a loop device the user passes is used as it is and stays attached" {
    lbt_stub lsblk 'case "$*" in *"-lnpo TYPE"*) printf "%s\n" loop part ;; *) printf "%s\n" "/dev/loop99 " "/dev/loop99p1 vfat" ;; esac'
    load_offline_lib
    offline_setup /dev/loop99
    offline_teardown
    run grep -q '^losetup' "$LOG"
    [ "$status" -ne 0 ]
}

# A running VM's qemu holds the disk open; here the test shell does.
@test "a disk another process holds open is refused for writing before anything is attached" {
    load_offline_lib
    exec 7<"$IMG"
    run offline_setup "$IMG" rw
    exec 7<&-
    [ "$status" -eq 4 ]
    [[ "$output" == *"has it open"* ]]
    [ ! -s "$LOG" ]
}

@test "a reader of a disk in use goes on, read-only, and says the picture can be old" {
    load_offline_lib
    exec 7<"$IMG"
    offline_setup "$IMG" ro 2> "$BATS_TEST_TMPDIR/err"
    exec 7<&-
    grep -q 'can be out of date' "$BATS_TEST_TMPDIR/err"
    grep -q 'losetup --find --show --read-only' "$LOG"
    offline_teardown
}

@test "a volume the host has LVM on or a mount from is refused for writing" {
    lbt_stub lsblk 'printf "%s\n" "/dev/loop99 lvm " "/dev/mapper/inner-root lvm "'
    load_offline_lib
    run offline_setup /dev/loop99 rw
    [ "$status" -eq 4 ]
    [[ "$output" == *"has the lvm device /dev/mapper/inner-root on it"* ]]
    lbt_stub lsblk 'printf "%s\n" "/dev/loop99 disk " "/dev/loop99p1 part /mnt/x"'
    run offline_setup /dev/loop99 rw
    [ "$status" -eq 4 ]
    [[ "$output" == *"is mounted at /mnt/x"* ]]
    [ ! -s "$LOG" ]
}

# A host's udev activates a guest's volume group on the partitions of a device
# that was just attached. lsblk lists it below the partition.
@test "what the host built on an attached device is removed before the device is let go" {
    lbt_stub lsblk 'case "$*" in *"NAME,TYPE /dev/loop99"*) [ -e "$LOG.gone" ] || printf "%s\n" "/dev/loop99 loop" "/dev/loop99p2 part" "/dev/mapper/guestvg-root lvm" ;; *) printf "%s\n" "/dev/loop99 " "/dev/loop99p1 vfat" ;; esac'
    lbt_stub dmsetup 'echo "dmsetup $*" >> "$LOG"; : > "$LOG.gone"'
    lbt_stub udevadm 'exit 0'
    load_offline_lib
    offline_setup "$IMG"
    offline_teardown
    local r d
    r=$(grep -n 'dmsetup remove /dev/mapper/guestvg-root' "$LOG" | cut -d: -f1)
    d=$(grep -n 'losetup --detach' "$LOG" | cut -d: -f1)
    [ -n "$r" ] && [ -n "$d" ] && [ "$r" -lt "$d" ]
}

# qemu-nbd prints "/dev/nbd0 disconnected" on standard output, which broke the
# JSON a tool had just written there.
@test "detaching a qcow2 image writes nothing to standard output" {
    lbt_stub file 'echo "QEMU QCOW2 Image (v3)"'
    lbt_stub qemu-nbd 'case "$1" in --disconnect) echo "/dev/loop99 disconnected" ;; esac'
    load_offline_lib
    offline_setup "$IMG"
    LAMBOOT_OFFLINE_NBD_DEV=/dev/loop99
    offline_teardown > "$BATS_TEST_TMPDIR/out"
    [ ! -s "$BATS_TEST_TMPDIR/out" ]
}

# A signal during offline_setup arrives before the mounts are recorded.
@test "a signal while the disk is being mounted unmounts what was mounted and detaches" {
    lbt_stub mount 'echo "mount $*" >> "$LOG"; mp="${@: -1}"; case "$*" in *loop99p1*) mkdir -p "$mp/EFI" ;; *) kill -TERM $PPID ;; esac'
    cat > "$BATS_TEST_TMPDIR/sig.sh" <<'SH'
source "$LBT_LIB"
require_root() { :; }
_offline_is_block() { [[ "$1" == /dev/loop99* ]]; }
offline_setup "$IMG"
SH
    export LBT_LIB
    run bash "$BATS_TEST_TMPDIR/sig.sh"
    [ "$status" -eq 143 ]
    grep -q 'umount .*/esp' "$LOG"
    grep -q 'losetup --detach /dev/loop99' "$LOG"
}

# The inspect mode attaches under --dry-run, and qemu-nbd went through the
# wrapper that only prints a command then: No partitions, "no vfat ESP found".
@test "a qcow2 image is attached for a read-only look under --dry-run" {
    lbt_stub file 'echo "QEMU QCOW2 Image (v3)"'
    load_offline_lib
    LAMBOOT_DRY_RUN=1
    offline_setup "$IMG" inspect
    grep -q '^qemu-nbd --connect=.*--read-only' "$LOG"
    offline_teardown
    grep -q "^partprobe /dev/nbd" "$LOG"
}

@test "a disk whose root is on LVM says why there's no root filesystem" {
    lbt_stub lsblk 'printf "%s\n" "/dev/loop99 " "/dev/loop99p1 vfat" "/dev/loop99p2 LVM2_member"'
    load_offline_lib
    offline_setup "$IMG"
    [[ "$LAMBOOT_OFFLINE_NO_ROOT" == *"inside LVM or encryption"* ]]
    offline_teardown
}

# A minimal install has no `file`.
@test "a qcow2 image is known for one without the file program" {
    lbt_stub file 'exit 127'
    load_offline_lib
    printf 'QFI\373\000\000\000\003' > "$IMG"
    offline_setup "$IMG"
    grep -q '^qemu-nbd --connect=' "$LOG"
    offline_teardown
}
