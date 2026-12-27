#!/usr/bin/env bats
# A BIOS disk that is already GPT, with GRUB in a BIOS boot partition (what
# Fedora's and openSUSE's installers make): to-uefi converts no table, it adds
# an ESP and the loader. The table is a real one, written and read by the real
# sgdisk on an image file; partitions and the tools that need root are stand-ins.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-method-c/helpers
load fixtures/small/migrate-legacy/helpers

setup() {
    lg_setup
    REAL_SGDISK=$(PATH=/usr/sbin:/sbin:/usr/bin command -v sgdisk) || skip "no sgdisk on this machine"
    export STUB_PTTYPE=gpt STUB_BLOCKDEV_SZ=4194304 STUB_SIZE_vda=4194304
    export STUB_PARTS="$ROOTDISK\n${ROOTDISK}1 1\n${ROOTDISK}2 2\n${ROOTDISK}3 3"
    export STUB_ROOT_SOURCE="${ROOTDISK}2" STUB_TYPE_vda2=ext4 STUB_TYPE_vda3=vfat STUB_UUID_vda3=ABCD-1234
    : > "${ROOTDISK}1"; : > "${ROOTDISK}2"; : > "${ROOTDISK}3"
    cat > "$BATS_TEST_TMPDIR/stubs/sgdisk" <<SGDISK
#!/bin/bash
printf '%s\n' "sgdisk \$*" >> "\$STUB_LOG"
exec "$REAL_SGDISK" "\$@"
SGDISK
}
teardown() { chmod -R u+rwx "$BATS_TEST_TMPDIR" 2>/dev/null || true; }

# gpt_disk ROOT_END: 2 GiB, a BIOS boot partition in sectors 2048-4095, the
# root from 4096 to ROOT_END (0: the last usable sector), GRUB's boot code.
gpt_disk() {
    truncate -s 0 "$ROOTDISK"; truncate -s 2G "$ROOTDISK"
    "$REAL_SGDISK" --new=1:2048:4095 --typecode=1:ef02 --new="2:4096:$1" --typecode=2:8300 "$ROOTDISK" >/dev/null
    lg_bytes "$ROOTDISK" 92 '\x00\x08\x00\x00\x00\x00\x00\x00'
    lg_bytes "$ROOTDISK" 384 'GRUB \0Geom\0'
    lg_bytes "$ROOTDISK" $((2048 * 512 + 88)) 'loading\0Geom\0'
}
entry() { "$REAL_SGDISK" -i "$1" "$ROOTDISK"; }
untouched() {
    [ "$(head -c 440 "$ROOTDISK" | sha256sum)" = "$BOOT_CODE" ] || { echo "the boot code changed" >&2; return 1; }
    [ "$(dd if="$ROOTDISK" bs=512 skip=2048 count=2048 status=none | sha256sum)" = "$CORE" ] || { echo "the BIOS boot partition changed" >&2; return 1; }
    [ "$(entry 1)" = "$P1" ] && [ "$(entry 2)" = "$P2" ] || { echo "an existing entry changed" >&2; return 1; }
}
remember() {
    BOOT_CODE=$(head -c 440 "$ROOTDISK" | sha256sum)
    CORE=$(dd if="$ROOTDISK" bs=512 skip=2048 count=2048 status=none | sha256sum)
    P1=$(entry 1); P2=$(entry 2)
}
convert() { lg_run --yes "$@"; }

@test "preflight keeps Legacy boot on a disk that is already GPT and writes nothing" {
    gpt_disk 2000000
    remember
    migrate_run preflight --disk "$ROOTDISK" --method A --esp-size 64
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"already GPT with GRUB in a BIOS boot partition"* ]]
    untouched
}

@test "an already GPT disk gets an ESP and loaders, and nothing else in its table changes" {
    gpt_disk 2000000
    remember
    convert
    [ "$status" -eq 0 ] || { echo "$output" >&2; cat "$STUB_LOG" >&2; return 1; }
    untouched
    entry 3 | grep -qi 'C12A7328-F81F-11D2-BA4B-00A0C93EC93B'
    ! grep -qE '^sgdisk --(mbrtogpt|zap-all)|^grub-install --target=i386-pc' "$STUB_LOG"
    [[ "$output" == *"isn't converted"* ]]
    [[ "$output" != *"Point of no return"* ]]
}

@test "with no free space the running system is refused before any write, with the ways out" {
    gpt_disk 0
    remember
    export STUB_FINDMNT_OUT=/
    printf '#!/bin/bash\nprintf "Block size:               4096\\nBlock count:              524288\\nFree blocks:              400000\\n"\n' > "$BATS_TEST_TMPDIR/stubs/dumpe2fs"
    chmod +x "$BATS_TEST_TMPDIR/stubs/dumpe2fs"
    convert
    [ "$status" -eq 4 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"--method B --disk $ROOTDISK"* && "$output" == *"--method C --esp-disk"* ]] || { echo "$output" >&2; return 1; }
    untouched
    ! grep -qE '^sgdisk --new|^(resize2fs|mkfs)' "$STUB_LOG"
}

@test "a run that stops after the ESP on a GPT disk says it still boots under Legacy firmware" {
    gpt_disk 2000000
    remember
    export STUB_RC_mkfs_vfat=1
    convert
    [ "$status" -ne 0 ]
    [[ "$output" == *"does NOT boot under UEFI"* && "$output" == *"still boots under Legacy"* ]] || { echo "$output" >&2; return 1; }
    untouched
}

@test "rollback of an already GPT conversion puts back the table, the first MiB and fstab" {
    gpt_disk 2000000
    remember
    FIRST=$(head -c 1048576 "$ROOTDISK" | sha256sum)
    cp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.before"
    cp "$LAMBOOT_ETC_ROOT/etc/default/grub" "$BATS_TEST_TMPDIR/grub.before" 2>/dev/null || :
    convert
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    run bash -c 'printf "restore-running-disk\n" | bash "$1" "$2" rollback --backup-dir "$3"' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" "$(lg_backup_dir)"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    untouched
    [ "$(head -c 1048576 "$ROOTDISK" | sha256sum)" = "$FIRST" ]
    ! entry 3 | grep -qi 'C12A7328'
    "$REAL_SGDISK" -v "$ROOTDISK" | grep -q 'No problems found'
    cmp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.before"
    [ ! -e "$BATS_TEST_TMPDIR/grub.before" ] || cmp "$LAMBOOT_ETC_ROOT/etc/default/grub" "$BATS_TEST_TMPDIR/grub.before"
}
