# A Method B target with two partitions, vdb1 and vdb2, whose contents the
# mount stub copies from a directory per partition. Load after the migrate
# harness, the Method C and the legacy-boot helpers.

rt_setup() {
    lg_setup
    FS="$BATS_TEST_TMPDIR/fs"
    mkdir -p "$FS"
    export RT_FS="$FS" STUB_PARTS="$VDB\n${VDB}1 1\n${VDB}2 2" STUB_SIZE_vdb=3145728
    export STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    export STUB_UUID_vdb1=AAAA-1111 STUB_UUID_vdb2=BBBB-2222
    export STUB_SGDISK_OUT='Disk identifier (GUID): 5B1C2D3E-1111-2222-3333-444455556666\nNumber  Start (sector)    End (sector)  Size       Code  Name\n   1            2048         2000   1.0 MiB   8300  Linux\n   2            2001         3000   1.0 MiB   8300  Linux'
    : > "$BATS_TEST_TMPDIR/dev/live"; : > "${VDB}1"; : > "${VDB}2"
    lg_grub_disk "$VDB"
    cat > "$BATS_TEST_TMPDIR/stubs/mount" <<'MOUNT'
#!/bin/bash
printf '%s\n' "mount $*" >> "$STUB_LOG"
dst="${*: -1}"; src="${*: -2:1}"
[[ -d "$RT_FS/${src##*/}" && -d "$dst" ]] && cp -a "$RT_FS/${src##*/}/." "$dst/"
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

# rt_system PART SPEC: an installed Debian on PART whose fstab mounts / from SPEC.
rt_system() {
    local d="$RT_FS/vdb$1"
    mkdir -p "$d/etc" "$d/usr/sbin" "$d/usr/bin" "$d/usr/lib/grub/i386-pc"
    : > "$d/usr/bin/apt-get"; chmod +x "$d/usr/bin/apt-get"
    printf 'ID=debian\n' > "$d/etc/os-release"
    printf '%s / ext4 defaults 0 1\n' "$2" > "$d/etc/fstab"
    : > "$d/usr/lib/grub/i386-pc/normal.mod"
    printf '#!/bin/sh\n' > "$d/usr/sbin/grub-install"; chmod +x "$d/usr/sbin/grub-install"
}
rt_data() { mkdir -p "$RT_FS/vdb$1"; : > "$RT_FS/vdb$1/photo.jpg"; }

rt_preflight() { migrate_run preflight --method B --disk "$VDB" --esp-size 64 "$@"; }
rt_says() { [[ "$output" == *"$1"* ]] || { echo "$output" >&2; return 1; }; }
rt_picked() { rt_says "root filesystem: ${VDB}$1"; }
