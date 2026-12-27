# Shared setup for the Method C, --stage and flag tests of lamboot-migrate.
# Loaded after the migrate harness: it replaces a few stubs with ones that
# answer per disk, so one test can have a root disk and a carrier disk.
#
# Two disks, both plain files: vda (the root disk, MBR, holds /) and vdb (the
# carrier, empty). STUB_*_<name> variables answer for one disk by its file name.

MC_DISK_BYTES=2147483648

mc_setup() {
    migrate_setup
    D="$BATS_TEST_TMPDIR/dev"
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    ROOTPART="$D/vda1"; : > "$ROOTPART"
    VDB=$(migrate_fake_disk vdb 00000000)
    VDC=$(migrate_fake_disk vdc 00000000)
    export STUB_ROOT_SOURCE="$ROOTPART" STUB_BACKING_DISKS="$ROOTDISK"
    export STUB_DISK_SIZE=$MC_DISK_BYTES STUB_PTTYPE=dos
    export STUB_PTTYPE_vdb="" STUB_PTTYPE_vdc=""
    export STUB_SGDISK_OUT='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         1000000   488.2 MiB   8300  Linux'
    export STUB_MBR_OUT="Number  Boot  Start   End   Size  Code\n   1   *  2048  1000000  x  83"
    export STUB_DISKS="$ROOTDISK disk\n$VDB disk"
    export STUB_PARTS="$VDB\n${VDB}1 1"
    export STUB_UUID=ROOT-0001 STUB_UUID_vdb1=ABCD-1234
    mc_make_stubs
    mkdir -p "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot" "$LAMBOOT_ETC_ROOT/etc/kernel"
    migrate_fake_pe "$LAMBOOT_ETC_ROOT/boot/efi/EFI/LamBoot/lambootx64.efi" lamboot
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    printf 'UUID=1111-2222 / ext4 defaults 0 1\n/dev/vda2 none swap sw 0 0\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
}

mc_make_stubs() {
    local s="$BATS_TEST_TMPDIR/stubs" name
    for name in update-grub grub2-mkconfig grub-mkconfig bootctl update-bootloader systemctl; do
        printf '#!/bin/bash\nprintf "%%s\\n" "${0##*/} $*" >> "$STUB_LOG"\n' > "$s/$name"
    done
    cat > "$s/lsblk" <<'LSBLK'
#!/bin/bash
printf '%s\n' "lsblk $*" >> "$STUB_LOG"
[[ -n "${STUB_LSBLK_FAIL:-}" ]] && exit 1
args=" $* "
dev="${*: -1}"; base="${dev##*/}"
var() { local v="$1_$base"; if [[ -v $v ]]; then printf '%s' "${!v}"; else printf '%s' "${2-}"; fi; }
case "$args" in
    *" -snlpo NAME,TYPE "*)
        [[ -n "${STUB_BACKING_DISKS:-}" ]] || exit 1
        for d in $STUB_BACKING_DISKS; do printf '%s disk\n' "$d"; done ;;
    *" -dnrpo NAME,TYPE "*) printf '%b\n' "${STUB_DISKS:-}" ;;
    *" -bdnr -o SIZE "*)   var STUB_SIZE "${STUB_DISK_SIZE:-}"; echo ;;
    *" -dnr -o SERIAL "*)  var STUB_SERIAL ""; echo ;;
    *" -dnr -o WWN "*)     var STUB_WWN ""; echo ;;
    *" -dnr -o PTTYPE "*)  var STUB_PTTYPE "${STUB_PTTYPE-dos}"; echo ;;
    *" -dnr -o TYPE "*)    var STUB_TYPE disk; echo ;;
    *" -dnr -o RM "*)      var STUB_RM 0; echo ;;
    *" -dnr -o PARTTYPE "*) var STUB_PARTTYPE c12a7328-f81f-11d2-ba4b-00a0c93ec93b; echo ;;
    *" -nPpo NAME,TYPE,FSTYPE,MOUNTPOINTS "*)
        f="STUB_TREE_$base"
        if [[ -n "${!f:-}" ]]; then printf '%b\n' "${!f}"
        else printf 'NAME="%s" TYPE="disk" FSTYPE="" MOUNTPOINTS=""\n' "$dev"; fi ;;
    *" -nPpo NAME,TYPE,PARTTYPE,PKNAME "*) [[ -n "${STUB_LSBLK_P:-}" ]] && cat -- "$STUB_LSBLK_P" ;;
    *" -nrpo NAME,PARTTYPE "*) [[ -z "${STUB_ESP_PARTTYPES:-}" ]] || printf '%b\n' "$STUB_ESP_PARTTYPES" ;;
    *" -lnpo NAME,PARTN "*) [[ -n "${STUB_PARTS:-}" ]] && printf '%b\n' "$STUB_PARTS"
        [[ -z "${LG_ESP_PART:-}" ]] || printf '%s%s %s\n' "$dev" "$LG_ESP_PART" "$LG_ESP_PART" ;;
    *) printf '%s\n' "${STUB_LSBLK_OUT:-}" ;;
esac
exit 0
LSBLK
    cat > "$s/wipefs" <<'WIPEFS'
#!/bin/bash
printf '%s\n' "wipefs $*" >> "$STUB_LOG"
dev="${*: -1}"; base="${dev##*/}"
v="STUB_WIPEFS_$base"
[[ " $* " == *" --no-act "* && -n "${!v:-}" ]] && printf '%b\n' "${!v}"
[[ -n "${STUB_WIPEFS_FAIL:-}" ]] && exit 1
exit 0
WIPEFS
    cat > "$s/blkid" <<'BLKID'
#!/bin/bash
printf '%s\n' "blkid $*" >> "$STUB_LOG"
dev="${*: -1}"; base="${dev##*/}"
[[ " $* " != *" PARTUUID "* || -z "${STUB_PARTUUID:-}" ]] || { printf '%s\n' "$STUB_PARTUUID"; exit 0; }
case " $* " in
    *" -p "*)
        v="STUB_BLKID_P_$base"
        [[ -n "${STUB_BLKID_P_FAIL:-}" ]] && exit 4
        if [[ -n "${!v:-}" ]]; then printf '%s\n' "${!v}"; exit 0; fi
        exit 2 ;;
    *" PTTYPE "*) v="STUB_PTTYPE_$base"; if [[ -v $v ]]; then printf '%s\n' "${!v}"; else printf '%s\n' "${STUB_PTTYPE-dos}"; fi ;;
    *" UUID "*)   v="STUB_UUID_$base"; if [[ -v $v ]]; then printf '%s\n' "${!v}"; else printf '%s\n' "${STUB_UUID:-1111-2222}"; fi ;;
    *" TYPE "*)   v="STUB_TYPE_$base"; printf '%s\n' "${!v:-${STUB_FSTYPE:-ext4}}" ;;
esac
exit 0
BLKID
    cat > "$s/findmnt" <<'FINDMNT'
#!/bin/bash
printf '%s\n' "findmnt $*" >> "$STUB_LOG"
[[ -n "${STUB_FINDMNT_FAIL:-}" ]] && exit 1
case " $* " in
    *" --mountpoint "*)
        p="${*: -1}"; mounted=1
        for m in ${STUB_MOUNTED:-}; do [[ "$m" == "$p" ]] && mounted=0; done
        [[ $mounted -eq 0 ]] || exit 1
        case " $* " in
            *" -o FSTYPE "*) printf '%s\n' "${STUB_ESP_FSTYPE:-vfat}" ;;
            *" -o SOURCE "*) printf '%s\n' "${STUB_ESP_SOURCE:-}" ;;
        esac
        exit 0 ;;
    *" -o SOURCE "*) printf '%s\n' "${STUB_ROOT_SOURCE:-}" ;;
    *" -o FSTYPE "*) printf '%s\n' "${STUB_ROOT_FSTYPE:-ext4}" ;;
    *) printf '%s\n' "${STUB_FINDMNT_OUT:-}" ;;
esac
exit 0
FINDMNT
    chmod +x "$s"/*
}

# mc_destructive_lines: every logged call that writes to a disk, a partition
# table, a filesystem or the firmware variables. Read-only forms (sgdisk -p and
# --print-mbr, sfdisk -d, wipefs --no-act, blkid, lsblk) are not in it.
mc_destructive_lines() {
    grep -E '^(dd |wipefs ([^-]|-[^-n]|--(all|force|backup))|mkfs|sfdisk (-N|--)|parted|partprobe|resize2fs|e2fsck|sgdisk (--mbrtogpt|--new|--zap|--delete|--clear|--load|--typecode|--change|--set|--attributes|-o|-n|-t))' "$STUB_LOG" || true
}

# mc_assert_root_never_written: no writing call names the root disk or any of its partitions.
mc_assert_root_never_written() {
    local bad
    bad=$(mc_destructive_lines | grep -F "$D/vda" || true)
    [[ -z "$bad" ]] || { echo "a writing call names the root disk:" >&2; echo "$bad" >&2; return 1; }
}

mc_assert_nothing_written() {
    local bad
    bad=$(mc_destructive_lines)
    [[ -z "$bad" ]] || { echo "a writing call was made:" >&2; echo "$bad" >&2; return 1; }
}

mc_run() { run bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$@" </dev/null; }

mc_run_stdin() { local t="$1"; shift; migrate_run_stdin "$t" "$@"; }
