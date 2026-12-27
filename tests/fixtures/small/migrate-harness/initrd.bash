#!/usr/bin/env bash
# Stand-ins for a converted disk whose table is the GPT one until the first MiB
# is put back, and for dracut and lsinitrd, whose listing is what lsinitrd
# prints for an image built with the ESP mounted.
initrd_standins() {
    local s="$BATS_TEST_TMPDIR/stubs"
    mv "$s/lsblk" "$s/lsblk.real"
    mv "$s/findmnt" "$s/findmnt.real"
    cat > "$s/lsblk" <<'X'
#!/bin/bash
case " $* " in
    *" -o UUID "*) case "${*: -1}" in *2) printf '%s\n' "$ESP_UUID" ;; *) echo aaaa-root ;; esac ;;
    *) exec "${0%/*}/lsblk.real" "$@" ;;
esac
X
    cat > "$s/findmnt" <<'X'
#!/bin/bash
case " $* " in
    *" -o SOURCE "*"/boot/efi"*) printf '%s\n' "${DISK}2" ;;
    *) exec "${0%/*}/findmnt.real" "$@" ;;
esac
X
    cat > "$s/partx" <<'X'
#!/bin/bash
if head -c 16 "${*: -1}" | grep -q G; then
    printf '2048 aaaaaaaa-0000-4000-8000-000000000001 1\n999424 bbbbbbbb-0000-4000-8000-000000000002 2\n'
else
    printf '2048 a1b2c3d4-01 1\n'
fi
X
    cat > "$s/mountpoint" <<'X'
#!/bin/bash
[[ "${*: -1}" == */boot/efi && -e "$ESP_MOUNTED" ]]
X
    cat > "$s/umount" <<'X'
#!/bin/bash
printf '%s\n' "umount $*" >> "$STUB_LOG"
[[ "${*: -1}" != */boot/efi ]] || rm -f "$ESP_MOUNTED"
X
    initrd_programs
}

# The programs alone, for a fixture that has its own disks.
initrd_programs() {
    local s="$BATS_TEST_TMPDIR/stubs"
    cat > "$s/lsinitrd" <<'X'
#!/bin/bash
printf 'Image: %s: 12M\n========================================================================\n' "$1"
cat "$1"
X
    cat > "$s/dracut" <<'X'
#!/bin/bash
printf '%s\n' "dracut $*" >> "$STUB_LOG"
[[ -z "${STUB_DRACUT_FAIL:-}" ]] || exit 1
out="${STUB_CHROOT_ROOT:-}$2"
printf 'drwxr-xr-x   2 root     root            0 Dec 26 12:00 etc\nrebuilt %s\n' "$3" > "$out"
[[ ! -e "$ESP_MOUNTED" ]] || waits_for_esp >> "$out"
X
    cat > "$s/waits_for_esp" <<'X'
#!/bin/bash
h='var/lib/dracut/hooks/initqueue/finished'
printf '%s\n' "-rw-r--r--   1 root     root           46 Dec 26 12:00 $h/devexists-\\x2fdev\\x2fdisk\\x2fby-uuid\\x2f$ESP_UUID.sh"
printf '%s\n' "lrwxrwxrwx   1 root     root           54 Dec 26 12:00 etc/systemd/system/initrd.target.wants/dev-disk-by\\x2duuid-${ESP_UUID/-/\\x2d}.device -> ../x"
X
    cat > "$s/chroot" <<'X'
#!/bin/bash
printf '%s\n' "chroot $*" >> "$STUB_LOG"
export STUB_CHROOT_ROOT="$1"
shift
exec "$@"
X
    chmod +x "$s"/*
}
