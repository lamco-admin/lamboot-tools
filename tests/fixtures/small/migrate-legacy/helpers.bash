# A BIOS disk whose loader is GRUB, on a plain file, and stubs that behave like
# the two writes of the conversion: sgdisk remembers the BIOS boot partition it
# was asked for, and grub-install writes boot code that points into it.
# Load after the migrate harness and the Method C helpers.

LG_TARGET_STUBS="sgdisk grub-install chroot mount umount"

lg_setup() {
    mc_setup
    export LG_GPT="$BATS_TEST_TMPDIR/gpt-state" LG_KEEP="$BATS_TEST_TMPDIR/disk-before"
    export STUB_SGDISK_OUT='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   9            2048         1128447   550.0 MiB   EF00  EFI System'
    export STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1" STUB_SIZE_vda=3145728
    # The ESP the listing shows is partition 9, apart from the root partition.
    export LG_ESP_PART=9 STUB_TYPE_vda9=vfat STUB_TYPE_vdb9=vfat STUB_UUID_vda9=ABCD-1234 STUB_UUID_vdb9=ABCD-1234
    : > "${ROOTDISK}9"; : > "${VDB}9"
    lg_grub_disk "$ROOTDISK"
    mkdir -p "$LAMBOOT_ETC_ROOT/usr/lib/grub/i386-pc"
    : > "$LAMBOOT_ETC_ROOT/usr/lib/grub/i386-pc/normal.mod"
    lg_stubs
}

lg_bytes() { printf '%b' "$3" | /usr/bin/dd of="$1" bs=1 seek="$2" conv=notrunc status=none; }

# lg_grub_disk DISK: MBR boot code of GRUB pointing at sector 1, where its core starts.
lg_grub_disk() {
    lg_bytes "$1" 92 '\x01\x00\x00\x00\x00\x00\x00\x00'
    lg_bytes "$1" 384 'GRUB \0Geom\0'
    lg_bytes "$1" 600 'loading\0Geom\0'
}

lg_stubs() {
    local s="$BATS_TEST_TMPDIR/stubs"
    cat > "$s/sgdisk" <<'SGDISK'
#!/bin/bash
printf '%s\n' "sgdisk $*" >> "$STUB_LOG"
for a in "$@"; do
    case "$a" in --backup=*) printf 'GPT-BACKUP-STUB\n' > "${a#--backup=}" ;; esac
done
disk="${*: -1}"
if [[ " $* " == *" --print-mbr "* ]]; then
    [[ -n "${STUB_MBR_OUT:-}" ]] && printf '%b\n' "$STUB_MBR_OUT"
elif [[ " $* " == *" -p "* ]]; then
    printf '%b\n' "${STUB_SGDISK_OUT:-}"
    [[ -s "$LG_GPT" ]] && printf '   2 %15s %15s   1007.0 KiB  EF02  BIOS boot\n' "$(cat "$LG_GPT")" 2047
elif [[ " $* " == *" --zap-all "* ]]; then
    rm -f "$LG_GPT"
elif [[ " $* " == *" --mbrtogpt "* ]]; then
    # What the real conversion does to the old core: the table takes sectors 1 to 33.
    head -c 16384 /dev/zero | /usr/bin/dd of="$disk" bs=512 seek=1 conv=notrunc status=none
    case " $* " in
        *ef02*) if [[ "$*" == *"--new=0:34:2047"* ]]; then echo 34 > "$LG_GPT"; else echo 4096 > "$LG_GPT"; fi ;;
    esac
    [[ -z "${STUB_SGDISK_CONVERT_RC:-}" ]] || exit "$STUB_SGDISK_CONVERT_RC"
fi
exit 0
SGDISK
    cat > "$s/grub-install" <<'GRUB'
#!/bin/bash
printf '%s\n' "grub-install $*" >> "$STUB_LOG"
if [[ " $* " != *" --target=i386-pc "* ]]; then
    esp="" id=""
    for a in "$@"; do
        case "$a" in --efi-directory=*) esp="${a#*=}" ;; --bootloader-id=*) id="${a#*=}" ;; esac
    done
    if [[ -n "$esp" && -n "$id" ]]; then
        mkdir -p "$LAMBOOT_ETC_ROOT$esp/EFI/$id"
        { printf 'MZ'; head -c 58 /dev/zero; printf '\x80\x00\x00\x00'; head -c 64 /dev/zero; printf 'PE\0\0'; head -c 20 /dev/zero; printf '\x0b\x02grub'; } > "$LAMBOOT_ETC_ROOT$esp/EFI/$id/grubx64.efi"
    fi
    exit 0
fi
disk="${*: -1}"
if [[ -n "${STUB_BIOS_GRUB_SIGNAL:-}" ]]; then kill "-$STUB_BIOS_GRUB_SIGNAL" "$PPID"; sleep 0.2; exit 0; fi
[[ -z "${STUB_BIOS_GRUB_RC:-}" ]] || exit "$STUB_BIOS_GRUB_RC"
[[ -z "${STUB_BIOS_GRUB_NOOP:-}" ]] || exit 0
[[ -s "$LG_GPT" ]] || exit 1
lba=$(cat "$LG_GPT")
put() { printf '%b' "$2" | /usr/bin/dd of="$disk" bs=1 seek="$1" conv=notrunc status=none; }
le() { local v=$1 i out=""; for i in 1 2 3 4 5 6 7 8; do out+=$(printf '\\x%02x' $((v & 255))); v=$((v >> 8)); done; printf '%s' "$out"; }
put 92 "$(le "$lba")"
put 384 'GRUB \0Geom\0'
put $((lba * 512)) 'loading\0Geom\0'
exit 0
GRUB
    cat > "$s/chroot" <<'CHROOT'
#!/bin/bash
printf '%s\n' "chroot $*" >> "$STUB_LOG"
shift
exec "$@"
CHROOT
    # Mounting "the target root" fills the mount point from LG_TARGET_TREE.
    cat > "$s/mount" <<'MOUNT'
#!/bin/bash
printf '%s\n' "mount $*" >> "$STUB_LOG"
dst="${*: -1}"
if [[ -n "${LG_TARGET_TREE:-}" && -d "$dst" && ( " $* " == *" ro"* || "$dst" == */mnt/lamboot-target ) ]]; then cp -a "$LG_TARGET_TREE/." "$dst/"; fi
exit 0
MOUNT
    cat > "$s/umount" <<'UMOUNT'
#!/bin/bash
printf '%s\n' "umount $*" >> "$STUB_LOG"
exit 0
UMOUNT
    chmod +x "$s"/*
}

lg_keep_disk() { head -c 1048576 "$ROOTDISK" > "$LG_KEEP"; }
lg_disk_is_as_before() { cmp -n 1048576 "$LG_KEEP" "$ROOTDISK"; }

lg_run() { run bash -c 'bash "$1" "$2" to-uefi --method A --disk "$3" --bootloader lamboot --esp-size 64 "${@:4}" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$ROOTDISK" "$@"; }
lg_run_typed() { local t="$1"; shift; migrate_run_stdin "$t" to-uefi --method A --disk "$ROOTDISK" --bootloader lamboot --esp-size 64 "$@"; }

lg_backup_dir() { ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-migrate-*; }
