# Shared setup for the lamboot-migrate safety tests (tests/migrate-*.bats).
# Loaded with: load fixtures/small/migrate-harness/helpers
#
# Nothing here touches the real system: every disk is a plain file under the
# test's scratch directory, every external program that could change a disk is
# a stub that records its call, and the backup root is redirected.

MIG_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
MIG_TOOL="$MIG_REPO/tools/lamboot-migrate"
MIG_HARNESS="$MIG_REPO/tests/fixtures/small/migrate-harness"

bats_require_minimum_version 1.5.0

# Programs that write to a disk, the partition table, the firmware variables or
# the mount table. A refusal path must never call one of the first four.
MIG_DESTRUCTIVE="sgdisk dd wipefs sfdisk"

migrate_setup() {
    export LAMBOOT_LIB_DIR="$MIG_REPO/lib"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lamboot-tools.lock"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    export LAMBOOT_STRICT_JSON=1
    export LAMBOOT_ETC_ROOT="$BATS_TEST_TMPDIR/sysroot"
    export STUB_LOG="$BATS_TEST_TMPDIR/stub-calls.log"
    export MIG_FIRMWARE=bios
    export STUB_DISK_SIZE=3145728
    mkdir -p "$TMPDIR" "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT" "$BATS_TEST_TMPDIR/dev"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/default" "$LAMBOOT_ETC_ROOT/boot/grub"
    printf 'UUID=0a0b0c0d-1111-2222-3333-444455556666 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    printf 'GRUB_TIMEOUT=0\n' > "$LAMBOOT_ETC_ROOT/etc/default/grub"
    : > "$STUB_LOG"
    migrate_make_stubs
}

# migrate_make_stubs: one stub per program, first on PATH. The destructive ones
# only record the call. dd is the exception: it records and then copies between
# plain files, so a test can compare the bytes a restore wrote.
migrate_make_stubs() {
    local s="$BATS_TEST_TMPDIR/stubs" name
    mkdir -p "$s"
    for name in sgdisk wipefs sfdisk efibootmgr partprobe mkfs.vfat mkfs.fat \
                e2fsck resize2fs mount umount grub-install lamboot-install \
                apt-get dpkg apt-cache rpm dnf pacman zypper cryptsetup lvdisplay losetup parted udevadm \
                systemctl reboot shutdown poweroff halt kexec; do
        printf '#!/bin/bash\nprintf "%%s\\n" "${0##*/} $*" >> "$STUB_LOG"\nexit "${STUB_RC_%s:-0}"\n' \
            "${name//[-.]/_}" > "$s/$name"
    done
    cat > "$s/sfdisk" <<'SFDISK'
#!/bin/bash
printf '%s\n' "sfdisk $*" >> "$STUB_LOG"
# The real one reads its script to the end; a stand-in that exits before that
# breaks the tool's pipe, now and then.
[[ " $*" != *" -N"* ]] || cat > /dev/null
exit "${STUB_RC_sfdisk:-0}"
SFDISK
    cat > "$s/pacman" <<PACMAN
#!/bin/bash
printf '%s\n' "pacman \$*" >> "\$STUB_LOG"
source "$(printf '%q' "$(dirname -- "${BASH_SOURCE[0]}")/../pacman-refuses.bash")"
pacman_refuses "\$@"
exit "\${STUB_RC_pacman:-0}"
PACMAN
    # An EFI grub-install leaves its loader on the ESP, where the converted
    # system's fallback path is filled from.
    for name in grub-install grub2-install; do cat > "$s/$name" <<'EFIGRUB'
#!/bin/bash
printf '%s\n' "${0##*/} $*" >> "$STUB_LOG"
rc="${STUB_RC_grub_install:-0}"
esp="" id=""
for a in "$@"; do
    case "$a" in --efi-directory=*) esp="${a#*=}" ;; --bootloader-id=*) id="${a#*=}" ;; esac
done
if [[ $rc -eq 0 && -n "$esp" && -n "$id" && -n "${LAMBOOT_ETC_ROOT:-}" ]]; then
    d="$LAMBOOT_ETC_ROOT$esp/EFI/$id"
    mkdir -p "$d"
    { printf 'MZ'; head -c 58 /dev/zero; printf '\x80\x00\x00\x00'; head -c 64 /dev/zero; printf 'PE\0\0'; head -c 20 /dev/zero; printf '\x0b\x02grub'; } > "$d/grubx64.efi"
fi
exit "$rc"
EFIGRUB
    done
    # The LamBoot binary lamboot-install would put on the ESP.
    mkdir -p "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot"
    : > "$LAMBOOT_ETC_ROOT/usr/share/lamboot/EFI/LamBoot/lambootx64.efi"
    cat > "$s/dd" <<'DD'
#!/bin/bash
printf '%s\n' "dd $*" >> "$STUB_LOG"
exec /usr/bin/dd "$@"
DD
    # lsblk: answers from STUB_* variables so a test decides what the "disk" is.
    cat > "$s/lsblk" <<'LSBLK'
#!/bin/bash
printf '%s\n' "lsblk $*" >> "$STUB_LOG"
[[ -n "${STUB_LSBLK_FAIL:-}" ]] && exit 1
args=" $* "
case "$args" in
    *" -snlpo NAME,TYPE "*)
        [[ -n "${STUB_BACKING_DISKS:-}" ]] || exit 1
        for d in $STUB_BACKING_DISKS; do printf '%s disk\n' "$d"; done ;;
    *" -bdnr -o SIZE "*)   printf '%s\n' "${STUB_DISK_SIZE:-}" ;;
    *" -dnr -o SERIAL "*)  printf '%s\n' "${STUB_DISK_SERIAL:-}" ;;
    *" -dnr -o WWN "*)     printf '%s\n' "${STUB_DISK_WWN:-}" ;;
    *" -dnr -o PTTYPE "*)  printf '%s\n' "${STUB_PTTYPE-dos}" ;;
    *" -nPpo NAME,TYPE,PARTTYPE,PKNAME "*) [[ -n "${STUB_LSBLK_P:-}" ]] && cat -- "$STUB_LSBLK_P" ;;
    *" -nrpo NAME,PARTTYPE "*) [[ -z "${STUB_ESP_PARTTYPES:-}" ]] || printf '%b\n' "$STUB_ESP_PARTTYPES" ;;
    *" -lnpo NAME,PARTN "*) [[ -n "${STUB_PARTS:-}" ]] && printf '%b\n' "$STUB_PARTS" ;;
    *) printf '%s\n' "${STUB_LSBLK_OUT:-}" ;;
esac
exit 0
LSBLK
    # partx: the plain files that stand in for disks carry no partition table.
    printf '#!/bin/bash\nprintf "%%s\\n" "partx $*" >> "$STUB_LOG"\n[[ -z "${STUB_PARTX_FAIL:-}" ]] || exit 1\n[[ -z "${STUB_PARTX:-}" ]] || printf "%%b\\n" "$STUB_PARTX"\nexit 0\n' > "$s/partx"
    cat > "$s/blockdev" <<'BLOCKDEV'
#!/bin/bash
printf '%s\n' "blockdev $*" >> "$STUB_LOG"
[[ -n "${STUB_BLOCKDEV_FAIL:-}" ]] && exit 1
printf '%s\n' "${STUB_BLOCKDEV_SZ:-20971520}"
BLOCKDEV
    cat > "$s/findmnt" <<'FINDMNT'
#!/bin/bash
printf '%s\n' "findmnt $*" >> "$STUB_LOG"
[[ -n "${STUB_FINDMNT_FAIL:-}" ]] && exit 1
case " $* " in
    *" -o SOURCE "*) printf '%s\n' "${STUB_ROOT_SOURCE:-}" ;;
    *" -o FSTYPE "*) printf '%s\n' "${STUB_ROOT_FSTYPE:-ext4}" ;;
    *) printf '%s\n' "${STUB_FINDMNT_OUT:-}" ;;
esac
exit 0
FINDMNT
    cat > "$s/blkid" <<'BLKID'
#!/bin/bash
printf '%s\n' "blkid $*" >> "$STUB_LOG"
[[ -n "${STUB_BLKID_FAIL:-}" ]] && exit 2
[[ " $* " != *" PARTUUID "* || -z "${STUB_PARTUUID:-}" ]] || { printf '%s\n' "$STUB_PARTUUID"; exit 0; }
case " $* " in
    " -U "*) [[ -n "${STUB_UUID_DEVICE:-}" ]] && printf '%s\n' "$STUB_UUID_DEVICE" || exit 2 ;;
    *" PTTYPE "*) printf '%s\n' "${STUB_PTTYPE-dos}" ;;
    *" UUID "*)   printf '%s\n' "${STUB_UUID:-1111-2222}" ;;
    *" TYPE "*)   printf '%s\n' "${STUB_FSTYPE:-ext4}" ;;
esac
exit 0
BLKID
    cat > "$s/sgdisk" <<'SGDISK'
#!/bin/bash
printf '%s\n' "sgdisk $*" >> "$STUB_LOG"
for a in "$@"; do
    case "$a" in
        --backup=*) printf 'GPT-BACKUP-STUB\n' > "${a#--backup=}" ;;
    esac
done
if [[ " $* " == *" --print-mbr "* ]]; then
    [[ -n "${STUB_MBR_OUT:-}" ]] && printf '%b\n' "$STUB_MBR_OUT"
elif [[ " $* " == *" -p "* ]]; then
    n=$(( $(cat "$STUB_LOG.sgp" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$STUB_LOG.sgp"
    if [[ $n -gt 1 && -n "${STUB_SGDISK_OUT2:-}" ]]; then printf '%b\n' "$STUB_SGDISK_OUT2"
    elif [[ -n "${STUB_SGDISK_OUT:-}" ]]; then printf '%b\n' "$STUB_SGDISK_OUT"; fi
fi
exit "${STUB_RC_sgdisk:-0}"
SGDISK
    printf '#!/bin/bash\nprintf "%%s\\n" "efibootmgr $*" >> "$STUB_LOG"\n[[ -n "${STUB_EFIBOOTMGR_FAIL:-}" ]] && exit 1\nprintf "%%b\\n" "${STUB_EFIBOOTMGR:-}"\n' > "$s/efibootmgr"
    chmod +x "$s"/*
    case ":$PATH:" in *":$s:"*) ;; *) PATH="$s:$PATH" ;; esac
    export PATH
}

# migrate_fake_disk NAME [SIGNATURE_HEX]: a 3 MiB plain file standing in for a
# disk, with a recognizable first MiB and the MBR disk signature (bytes 440 to
# 443) set. Prints the path. Every fake disk is 3145728 bytes, which is what
# the lsblk stub reports unless a test sets STUB_DISK_SIZE.
migrate_fake_disk() {
    local name="$1" sig="${2:-a1b2c3d4}" disk="$BATS_TEST_TMPDIR/dev/$1"
    head -c 3145728 /dev/zero | tr '\0' 'D' > "$disk"
    printf '%b' "$(printf '%s' "$sig" | awk '{for(i=1;i<=8;i+=2) printf "\\x%s", substr($0,i,2)}')" \
        | /usr/bin/dd of="$disk" bs=1 seek=440 conv=notrunc status=none
    printf '%s' "$disk"
}

# migrate_backup_dir TOOLNAME: create an empty private backup directory the way
# the library does (0700, <root>/lamboot-TOOL-RUNID). Prints the path.
migrate_backup_dir() {
    local tool="$1" id
    id="2026-12-24T10-00-00-$(printf '%06x' "$RANDOM$RANDOM" | head -c 6)"
    local dir="$LAMBOOT_BACKUP_ROOT/lamboot-$tool-$id"
    mkdir -m 0700 "$dir"
    printf '{\n  "schema_version": "v1",\n  "tool": "%s",\n  "tool_version": "0.7.6",\n  "toolkit_version": "0.9.2",\n  "run_id": "%s",\n  "timestamp": "2026-12-24T10:00:00Z",\n  "host": "fixture",\n  "command": "lamboot-migrate"\n}\n' \
        "$tool" "$id" > "$dir/MANIFEST.json"
    printf '%s' "$dir"
}

# migrate_to_lamboot_backup: what do_to_lamboot leaves behind (manifest and the
# NVRAM snapshot, nothing else).
migrate_to_lamboot_backup() {
    local dir
    dir=$(migrate_backup_dir to-lamboot)
    printf 'BootCurrent: 0001\nBootOrder: 0001,0002\nBoot0001* debian\tHD(1,GPT,x)/File(\\EFI\\debian\\shimx64.efi)\n' > "$dir/efi-vars.txt"
    printf '%s' "$dir"
}

# migrate_to_uefi_backup DISK: a complete to-uefi backup of DISK, laid out as
# to_uefi_phase_3_backup writes it. Prints the path.
migrate_to_uefi_backup() {
    local disk="$1" dir sig
    dir=$(migrate_backup_dir migrate)
    head -c 1048576 "$disk" > "$dir/mbr-raw.bin"
    printf 'GPT-BACKUP-STUB\n' > "$dir/partition-table.gpt"
    printf 'UUID=0000 / ext4 defaults 0 1\n' > "$dir/fstab.pre-rewrite"
    printf 'GRUB_TIMEOUT=5\n' > "$dir/default-grub"
    printf 'format 1\nmethod A\nroot_part 1\nroot_uuid abcd-1234\n' > "$dir/run-state.txt"
    printf 'BootOrder: 0001\n' > "$dir/efi-vars.txt"
    sig=$(od -An -tx1 -j440 -N4 "$dir/mbr-raw.bin" | tr -d ' \n')
    printf 'format 1\nkind to-uefi\ndisk %s\nsize_bytes %s\nserial %s\nwwn %s\nsignature %s\n' \
        "$disk" "$(stat -c %s "$disk")" "${STUB_DISK_SERIAL:-}" "${STUB_DISK_WWN:-}" "$sig" \
        > "$dir/disk-identity.txt"
    (cd "$dir" && sha256sum -- mbr-raw.bin partition-table.gpt fstab.pre-rewrite default-grub disk-identity.txt > SHA256SUMS)
    printf '%s' "$dir"
}

# migrate_converted_disk DISK: DISK holds a converted system that isn't the
# running one, so a rollback mounts it. mount is a stub: the files are these.
migrate_converted_disk() {
    export STUB_UUID_DEVICE="${1}1"
    TARGET="$LAMBOOT_ETC_ROOT/mnt/lamboot-target"
    mkdir -p "$TARGET/etc/default"
    printf 'UUID=converted / ext4 defaults 0 1\n' > "$TARGET/etc/fstab"
}

# migrate_run ARGS...: run the tool's main as root with the fixture overrides.
migrate_run() {
    run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$@" < /dev/null
}

# migrate_run_stdin TEXT ARGS...: same, with TEXT on standard input.
migrate_run_stdin() {
    local text="$1"; shift
    run bash -c 'printf "%s\n" "$1" | bash "$2" "$3" "${@:4}"' _ "$text" "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$@"
}

stub_calls_of() {
    local name="$1"
    grep -E "^$name( |\$)" "$STUB_LOG" || true
}

# assert_no_destructive_call: none of sgdisk, dd, wipefs, sfdisk was called.
# sgdisk's read-only forms (print, verify, backup to a file) don't count.
assert_no_destructive_call() {
    local name calls
    for name in $MIG_DESTRUCTIVE; do
        calls=$(grep -E "^$name( |\$)" "$STUB_LOG" || true)
        if [[ "$name" == sgdisk ]]; then
            calls=$(printf '%s\n' "$calls" | grep -vE '^sgdisk (-p|--print|-O|--print-mbr|-v|--verify|--backup=)' || true)
        fi
        if [[ -n "${calls//[[:space:]]/}" ]]; then
            echo "destructive stub was called: $name" >&2
            cat "$STUB_LOG" >&2
            return 1
        fi
    done
}

# migrate_fake_pe PATH [TAG]: a minimal PE32+ image (MZ, e_lfanew 0x80, PE
# signature, optional-header magic 0x20b) with TAG as its body, so two files
# with different tags differ in content but both pass the PE check.
migrate_fake_pe() {
    local path="$1" tag="${2:-x}"
    mkdir -p "$(dirname -- "$path")"
    {
        printf 'MZ'
        head -c 58 /dev/zero
        printf '\x80\x00\x00\x00'
        head -c 64 /dev/zero
        printf 'PE\0\0'
        head -c 20 /dev/zero
        printf '\x0b\x02'
        printf '%s' "$tag"
    } > "$path"
}

# migrate_healthy_esp DIR: an ESP laid out like the Fedora lab guests: the
# fallback BOOTX64.EFI is a copy of the distro's shim, GRUB sits beside it.
migrate_healthy_esp() {
    local esp="$1"
    migrate_fake_pe "$esp/EFI/fedora/shimx64.efi" shim
    migrate_fake_pe "$esp/EFI/fedora/grubx64.efi" grub
    mkdir -p "$esp/EFI/BOOT"
    cp "$esp/EFI/fedora/shimx64.efi" "$esp/EFI/BOOT/BOOTX64.EFI"
}
