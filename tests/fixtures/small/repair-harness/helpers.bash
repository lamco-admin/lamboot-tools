# Shared setup for the lamboot-repair and lamboot-esp safety tests
# (tests/repair-*.bats, tests/esp-*.bats). Loaded with:
#   load fixtures/small/repair-harness/helpers
#
# Nothing here touches the real system: the ESP is a directory under the test's
# scratch area, the mount table is a text file the mount, umount and findmnt
# stubs keep, and every other program that could change a disk, a mount or the
# firmware variables is a stub that records its call in $STUB_LOG.

RH_REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
# RH_REPAIR and RH_ESPTOOL can be set to another copy of a tool, to run a test
# against the tool as it was before a fix.
RH_REPAIR="${RH_REPAIR:-$RH_REPO/tools/lamboot-repair}"
RH_ESPTOOL="${RH_ESPTOOL:-$RH_REPO/tools/lamboot-esp}"
RH_ASROOT="$RH_REPO/tests/fixtures/small/repair-harness/as-root.sh"

bats_require_minimum_version 1.5.0

rh_setup() {
    export LAMBOOT_LIB_DIR="$RH_REPO/lib"
    export TMPDIR="$BATS_TEST_TMPDIR/tmp"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/xdg"
    export LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/lamboot-tools.lock"
    export LAMBOOT_BACKUP_ROOT="$BATS_TEST_TMPDIR/backups"
    export LAMBOOT_ETC_ROOT="$BATS_TEST_TMPDIR/sysroot"
    export LAMBOOT_EFIVARS_DIR="$BATS_TEST_TMPDIR/efivars"
    export LAMBOOT_STRICT_JSON=1
    export STUB_LOG="$BATS_TEST_TMPDIR/stub-calls.log"
    export RH_MNT="$BATS_TEST_TMPDIR/mounts"
    export RH_ESP="$BATS_TEST_TMPDIR/boot/efi"
    export RH_ESP_DEV="$BATS_TEST_TMPDIR/stub-esp1.img"
    mkdir -p "$TMPDIR" "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT" "$LAMBOOT_ETC_ROOT/etc" \
             "$LAMBOOT_EFIVARS_DIR" "$RH_ESP"
    chmod 0700 "$XDG_RUNTIME_DIR" "$LAMBOOT_BACKUP_ROOT"
    : > "$STUB_LOG"
    : > "$RH_MNT"
    head -c 262144 /dev/urandom > "$RH_ESP_DEV"
    rh_make_stubs
}

# rh_mount_esp [OPTIONS]: record the ESP as mounted with OPTIONS.
rh_mount_esp() {
    printf '%s\t%s\tvfat\t%s\n' "$RH_ESP" "$RH_ESP_DEV" \
        "${1:-rw,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro}" > "$RH_MNT"
}

# rh_calls PATTERN: the recorded stub calls matching the pattern.
rh_calls() { grep -E -- "$1" "$STUB_LOG" || true; }

rh_make_stubs() {
    local s="$BATS_TEST_TMPDIR/stubs" name
    mkdir -p "$s"
    for name in sync udevadm partprobe systemctl chattr mkfs.vfat sgdisk; do
        printf '#!/bin/bash\nprintf "%%s\\n" "${0##*/} $*" >> "$STUB_LOG"\nexit "${STUB_RC_%s:-0}"\n' "${name//[-.]/_}" > "$s/$name"
    done
    # dd reads and writes the scratch files for real and never a device node.
    cat > "$s/dd" <<'STUB'
#!/bin/bash
printf '%s\n' "dd $*" >> "$STUB_LOG"
for a in "$@"; do [[ "$a" == of=/dev/* && "$a" != of=/dev/null ]] && exit "${STUB_RC_dd:-0}"; done
[[ -n "${STUB_RC_dd:-}" ]] && exit "$STUB_RC_dd"
exec /usr/bin/dd "$@"
STUB
    cat > "$s/findmnt" <<'STUB'
#!/bin/bash
printf '%s\n' "findmnt $*" >> "$STUB_LOG"
col="" target="" source=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) col="$2"; shift 2 ;;
        --target|-T) target="$2"; shift 2 ;;
        -S) source="$2"; shift 2 ;;
        -rn) shift ;;
        -n|-r|-l) shift ;;
        *) target="$1"; shift ;;
    esac
done
[[ -n "${STUB_FINDMNT_FAIL:-}" ]] && exit 1
if [[ -n "$source" ]]; then line=$(awk -F'\t' -v s="$source" '$2 == s { print; exit }' "$RH_MNT")
else line=$(awk -F'\t' -v t="$target" '$1 == t { print; exit }' "$RH_MNT"); fi
[[ -n "$line" ]] || exit 1
IFS=$'\t' read -r tg src fs opts <<< "$line"
case "$col" in
    SOURCE) printf '%s\n' "$src" ;;
    FSTYPE) printf '%s\n' "$fs" ;;
    OPTIONS) printf '%s\n' "$opts" ;;
    TARGET) printf '%s\n' "$tg" ;;
    *) printf '%s %s %s %s\n' "$tg" "$src" "$fs" "$opts" ;;
esac
STUB
    cat > "$s/mount" <<'STUB'
#!/bin/bash
printf '%s\n' "mount $*" >> "$STUB_LOG"
opts="" fstype="" args=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) opts="$2"; shift 2 ;;
        -t) fstype="$2"; shift 2 ;;
        --) shift ;;
        *) args+=("$1"); shift ;;
    esac
done
if [[ ",$opts," == *,remount,* ]]; then
    [[ -n "${STUB_REMOUNT_FAIL:-}" ]] && { echo "mount: stub remount failure" >&2; exit 32; }
    mp="${args[-1]}"
    grep -q "^$mp"$'\t' "$RH_MNT" || exit 32
    want=rw; [[ ",$opts," == *,ro,* ]] && want=ro
    awk -F'\t' -v OFS='\t' -v t="$mp" -v w="$want" '$1 == t { n = split($4, a, ","); o = w; for (i = 1; i <= n; i++) if (a[i] != "rw" && a[i] != "ro") o = o "," a[i]; $4 = o } { print }' "$RH_MNT" > "$RH_MNT.new" && mv "$RH_MNT.new" "$RH_MNT"
    exit 0
fi
[[ -n "${STUB_MOUNT_FAIL:-}" ]] && { echo "mount: stub failure" >&2; exit 32; }
if [[ ${#args[@]} -eq 1 ]]; then
    mp="${args[0]}"; dev="$RH_ESP_DEV"
    fstab="$LAMBOOT_ETC_ROOT/etc/fstab"
    opts=$(awk -v m="$mp" '$1 !~ /^#/ && $2 == m { print $4; exit }' "$fstab" 2>/dev/null)
    [[ -n "$opts" ]] || { echo "mount: $mp: can't find in fstab" >&2; exit 1; }
    opts="rw,relatime,${opts//defaults/}"
else
    dev="${args[0]}"; mp="${args[1]}"
    case ",$opts," in *,ro,*|*,rw,*) ;; *) opts="rw,${opts}" ;; esac
fi
printf '%s\t%s\tvfat\t%s\n' "$mp" "$dev" "$opts" >> "$RH_MNT"
STUB
    cat > "$s/umount" <<'STUB'
#!/bin/bash
printf '%s\n' "umount $*" >> "$STUB_LOG"
[[ -n "${STUB_BUSY:-}" ]] && { echo "umount: ${*: -1}: target is busy." >&2; exit 32; }
mp="${*: -1}"
grep -q "^$mp"$'\t' "$RH_MNT" || { echo "umount: $mp: not mounted." >&2; exit 32; }
awk -F'\t' -v t="$mp" '$1 != t' "$RH_MNT" > "$RH_MNT.new" && mv "$RH_MNT.new" "$RH_MNT"
STUB
    cat > "$s/fsck.fat" <<'STUB'
#!/bin/bash
dev="${*: -1}"
state=unmounted
awk -F'\t' -v d="$dev" '$2 == d { f = 1 } END { exit !f }' "$RH_MNT" && state=MOUNTED
printf '%s\n' "fsck.fat $* [$state]" >> "$STUB_LOG"
case " $* " in
    *" -n "*) exit "${STUB_FSCK_N_RC:-0}" ;;
    *) # STUB_FSCK_WRITES: the repair changes the partition's bytes.
       [[ -n "${STUB_FSCK_WRITES:-}" ]] && printf 'REPAIRED' | /usr/bin/dd of="$dev" conv=notrunc status=none
       exit "${STUB_FSCK_A_RC:-0}" ;;
esac
STUB
    # mokutil, as 0.7 prints: MOK is "enrolled" (the default), "new" (a request
    # waiting), "none" or "fail"; db holds Microsoft's CA, and LamBoot's with
    # STUB_DB=lamboot.
    cat > "$s/mokutil" <<'STUB'
#!/bin/bash
printf '%s\n' "mokutil $*" >> "$STUB_LOG"
cert() { printf '[key %s]\nSHA1 Fingerprint: ea:ce:83:d7:ad:ef:24:b2:46:22:f9:e3:14:d6:70:b2:d0:e4:4f:dc\nCertificate:\n    Data:\n        Issuer: %s\n        Subject: %s\n' "$1" "$2" "$2"; }
lamboot='C=US, ST=IL, O=Lamco Development, OU=LamBoot, CN=LamBoot Release Signing Key 2026/emailAddress=office@lamco.io'
mok="${STUB_MOK:-enrolled}"
[[ "$mok" != fail ]] || { echo "EFI variables are not supported on this system" >&2; exit 1; }
case "$1" in
    --list-enrolled) if [[ "$mok" == enrolled ]]; then cert 1 "$lamboot"; else echo "MokListRT is empty"; fi ;;
    --list-new) if [[ "$mok" == new ]]; then cert 1 "$lamboot"; else echo "MokNew is empty"; fi ;;
    --db) cert 1 'C=US, O=Microsoft Corporation, CN=Microsoft Corporation UEFI CA 2011'
          [[ "${STUB_DB:-}" != lamboot ]] || cert 2 "$lamboot" ;;
esac
exit 0
STUB
    printf '#!/bin/bash\nprintf "%%s\\n" "efibootmgr $*" >> "$STUB_LOG"\nprintf "%%b\\n" "${STUB_EFIBOOTMGR-BootOrder: 0001\\nBoot0001* LamBoot}"\n' > "$s/efibootmgr"
    printf '#!/bin/bash\nprintf "%%s\\n" "blkid $*" >> "$STUB_LOG"\n[[ "$*" == *PART_ENTRY_UUID* ]] && { printf "%%s\\n" "${STUB_PARTUUID-1111-2222}"; exit 0; }\n[[ "$*" == *UUID* ]] && printf "%%s\\n" "${STUB_UUID:-AAAA-BBBB}"\nexit 0\n' > "$s/blkid"
    cat > "$s/lsblk" <<'STUB'
#!/bin/bash
printf '%s\n' "lsblk $*" >> "$STUB_LOG"
case " $* " in
    *" PKNAME "*) printf '%s\n' "${STUB_DISK:-stubdisk}" ;;
    *" PARTN "*) printf '%s\n' "${STUB_PARTN:-1}" ;;
    *" NAME,PARTTYPE "*) [[ -n "${STUB_ESP_UNMOUNTED_DEV:-}" ]] && printf '%s c12a7328-f81f-11d2-ba4b-00a0c93ec93b\n' "$STUB_ESP_UNMOUNTED_DEV" ;;
esac
exit 0
STUB
    chmod +x "$s"/*
    case ":$PATH:" in *":$s:"*) ;; *) PATH="$s:$PATH" ;; esac
    export PATH
}

# rh_stub_cp BODY: a cp that runs BODY first and then the real cp, to fail or
# slow down one kind of copy (BODY sees the arguments).
rh_stub_cp() {
    printf '#!/bin/bash\n%s\nexec /usr/bin/cp "$@"\n' "$1" > "$BATS_TEST_TMPDIR/stubs/cp"
    chmod +x "$BATS_TEST_TMPDIR/stubs/cp"
}

# rh_tree DIR: one line per entry with type, mode, size and, for files, the
# sha256, sorted. Two listings that are equal mean nothing under DIR changed.
rh_tree() {
    (cd "$1" && find . -mindepth 1 -printf '%y %m %s %p\n' | LC_ALL=C sort | while read -r t m s p; do
        if [[ "$t" == f ]]; then printf '%s %s %s %s %s\n' "$t" "$m" "$s" "$(sha256sum -- "$p" | cut -c1-16)" "$p"
        else printf '%s %s %s - %s\n' "$t" "$m" "$s" "$p"; fi
    done)
}

# rh_dist DIR [signed]: a LamBoot dist tree with a binary, two modules, a module
# manifest and a policy; the bytes name the file so a swap shows in a hash.
rh_dist() {
    local d="$1"
    mkdir -p "$d/EFI/LamBoot/modules"
    printf 'NEW-LAMBOOT-BINARY\n' > "$d/EFI/LamBoot/lambootx64.efi"
    printf 'NEW-M1\n' > "$d/EFI/LamBoot/modules/m1.efi"
    printf 'NEW-M2\n' > "$d/EFI/LamBoot/modules/m2.efi"
    printf '[modules]\n' > "$d/EFI/LamBoot/modules/manifest.toml"
    printf '[policy]\nnew = true\n' > "$d/EFI/LamBoot/policy.toml"
}

# rh_fake_shim FILE TAG [SECOND_STAGE]: a file the tool's rules identify as a
# shim: the strings a real shim carries, and its second-stage name as the
# UTF-16 string with two leading backslashes.
rh_fake_shim() {
    { printf 'SHIM-%s MokManager shim_lock UEFI Shim\n' "$2"
      printf '%s' "\\\\${3:-grubx64.efi}" | iconv -f ascii -t utf-16le
      printf '\n'; } > "$1"
}
rh_fake_grub()    { printf 'GRUB-%s GRUB version grub_main\n' "$2" > "$1"; }
rh_fake_lamboot() { printf 'REAL-LAMBOOT-BINARY-%s LamBoot\n' "$2" > "$1"; }

# rh_secure_boot on|off|unset: the SecureBoot firmware variable the tool reads.
rh_secure_boot() {
    local f="$LAMBOOT_EFIVARS_DIR/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    rm -f "$f"
    case "$1" in
        on)  printf '\x06\x00\x00\x00\x01' > "$f" ;;
        off) printf '\x06\x00\x00\x00\x00' > "$f" ;;
    esac
}

# rh_esp_installed [DIR]: an ESP the way lamboot-install leaves it on a shim
# guest (the tree of the 2026-12-24 lab clone, with small files).
rh_esp_installed() {
    local e="${1:-$RH_ESP}"
    mkdir -p "$e/EFI/BOOT" "$e/EFI/debian" "$e/EFI/LamBoot/modules" "$e/loader/entries"
    rh_fake_shim "$e/EFI/debian/shimx64.efi" DEBIAN
    rh_fake_grub "$e/EFI/debian/grubx64.efi" DEBIAN
    printf 'MM-DEBIAN\n'  > "$e/EFI/debian/mmx64.efi"
    printf 'FB-DEBIAN\n'  > "$e/EFI/debian/fbx64.efi"
    printf 'shim,Debian,shimx64.efi\n' > "$e/EFI/debian/BOOTX64.CSV"
    rh_fake_shim "$e/EFI/BOOT/BOOTX64.EFI" DEBIAN
    printf 'FB-DEBIAN\n'  > "$e/EFI/BOOT/fbx64.efi"
    printf 'MM-DEBIAN\n'  > "$e/EFI/BOOT/mmx64.efi"
    rh_fake_grub "$e/EFI/BOOT/grubx64.efi" DEBIAN
    rh_fake_lamboot "$e/EFI/LamBoot/lambootx64.efi" v1
    rh_fake_shim "$e/EFI/LamBoot/shimx64.efi" DEBIAN
    rh_fake_lamboot "$e/EFI/LamBoot/grubx64.efi" v1
    printf 'MM-DEBIAN\n'  > "$e/EFI/LamBoot/mmx64.efi"
    printf 'REAL-M1\n'    > "$e/EFI/LamBoot/modules/m1.efi"
    printf '[modules]\nreal = true\n' > "$e/EFI/LamBoot/modules/manifest.toml"
    printf '[policy]\nreal = true\n' > "$e/EFI/LamBoot/policy.toml"
    printf 'title Debian\n' > "$e/loader/entries/debian.conf"
}

# rh_repair_setup: the state of a healthy shim guest for the repair tests: the
# installed ESP mounted read-write with the options of the lab guest, Secure
# Boot on, a Debian os-release and an fstab line for the ESP.
rh_repair_setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
    rh_secure_boot on
    printf 'ID=debian\nNAME="Debian GNU/Linux"\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    printf '/dev/vda1 / ext4 defaults 0 1\nUUID=AAAA-BBBB %s vfat umask=0077,shortname=winnt 0 1\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    printf '%s\n' "$RH_ESP_DEV" > /dev/null
}

# rh_repair ARGS...: run lamboot-repair as root, stdout in $output, stderr in $stderr.
rh_repair() { run --separate-stderr timeout 30 bash "$RH_ASROOT" "$RH_REPAIR" "$@"; }

# rh_repair_typed WORD ARGS...: the same with WORD typed on stdin.
rh_repair_typed() {
    local word="$1"; shift
    run --separate-stderr bash -c 'printf "%s\n" "$1" | timeout 30 bash "$2" "$3" "${@:4}"' _ "$word" "$RH_ASROOT" "$RH_REPAIR" "$@"
}

# rh_esp_fedora: a stock Fedora ESP (lab VMs 140 and 201): the fallback is shim
# with only fbx64.efi beside it; the real loaders and BOOTX64.CSV are in
# EFI/fedora.
rh_esp_fedora() {
    local e="$RH_ESP"
    rm -rf "$e/EFI"
    mkdir -p "$e/EFI/BOOT" "$e/EFI/fedora"
    rh_fake_shim "$e/EFI/fedora/shimx64.efi" FEDORA
    rh_fake_grub "$e/EFI/fedora/grubx64.efi" FEDORA
    printf 'MM-FEDORA\n' > "$e/EFI/fedora/mmx64.efi"
    printf 'shimx64.efi,Fedora,,This is the boot entry for Fedora\n' > "$e/EFI/fedora/BOOTX64.CSV"
    cp "$e/EFI/fedora/shimx64.efi" "$e/EFI/BOOT/BOOTX64.EFI"
    printf 'FB-FEDORA\n' > "$e/EFI/BOOT/fbx64.efi"
}
