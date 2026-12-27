#!/usr/bin/env bats
# A kernel installed between a conversion and its rollback gets, where dracut
# stores its device waits (openSUSE, Ubuntu 26.04), an initrd that waits for
# the ESP. Rollback takes the ESP away, so it has to rebuild that initrd.

load fixtures/small/migrate-harness/helpers
load fixtures/small/migrate-harness/initrd

ESP_UUID=43FF-0DAB

setup() {
    migrate_setup
    DISK=$(migrate_fake_disk vdb a1b2c3d4)
    ROOTDISK=$(migrate_fake_disk vda 0badf00d)
    export STUB_ROOT_SOURCE="$DISK" STUB_BACKING_DISKS="$DISK"
    export STUB_PARTS="${DISK}1 1\n${DISK}2 2"
    export DISK ESP_UUID ESP_MOUNTED="$BATS_TEST_TMPDIR/esp.mounted"
    dir=$(migrate_to_uefi_backup "$DISK")
    printf 'format 1\npartuuid bbbbbbbb-0000-4000-8000-000000000002\n' > "$dir/esp-created.txt"
    head -c 1048576 /dev/zero | tr '\0' 'G' | /usr/bin/dd of="$DISK" bs=1M conv=notrunc status=none
    printf '\xa1\xb2\xc3\xd4' | /usr/bin/dd of="$DISK" bs=1 seek=440 conv=notrunc status=none
    export STUB_PTTYPE=gpt
    initrd_standins
}

# system ROOT: a converted system with a kernel from before the conversion and
# one installed after it.
system() {
    local root="$1" k
    mkdir -p "$root/boot/grub2" "$root/usr/bin" "$root/usr/lib/modules/6.1-old" "$root/usr/lib/modules/6.2-new"
    : > "$root/usr/bin/dracut"; chmod +x "$root/usr/bin/dracut"
    for k in 6.1-old 6.2-new; do
        : > "$root/boot/vmlinuz-$k"
        printf 'drwxr-xr-x   2 root     root            0 Dec 26 12:00 etc\noriginal %s\n' "$k" > "$root/boot/initrd-$k"
    done
    "$BATS_TEST_TMPDIR/stubs/waits_for_esp" >> "$root/boot/initrd-6.2-new"
    printf 'linux /boot/vmlinuz-6.1-old\nlinux /boot/vmlinuz-6.2-new\n' > "$root/boot/grub2/grub.cfg"
}

running_system() { system "$LAMBOOT_ETC_ROOT"; : > "$ESP_MOUNTED"; }
rollback_it() { migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" "$@"; }

@test "rollback rebuilds the initrd that waits for the ESP, with the ESP unmounted, and only that one" {
    running_system
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -q "$ESP_UUID" "$LAMBOOT_ETC_ROOT/boot/initrd-6.2-new"
    grep -q 'rebuilt 6.2-new' "$LAMBOOT_ETC_ROOT/boot/initrd-6.2-new"
    grep -q 'original 6.1-old' "$LAMBOOT_ETC_ROOT/boot/initrd-6.1-old"
    [ "$(grep -c '^dracut ' "$STUB_LOG")" -eq 1 ]
    [ -z "$(ls "$LAMBOOT_ETC_ROOT"/boot/*.lamboot-new 2>/dev/null)" ]
    [[ "$output" != *"WON'T BOOT"* && "$output" != *"boot menu"* ]]
}

@test "rollback from live media rebuilds in the converted system, with /dev, /proc and /sys bound" {
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK" STUB_UUID_DEVICE="${DISK}1"
    migrate_converted_disk "$DISK"
    system "$TARGET"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q 'rebuilt 6.2-new' "$TARGET/boot/initrd-6.2-new"
    grep -q "^chroot $TARGET dracut --force /boot/initrd-6.2-new.lamboot-new 6.2-new\$" "$STUB_LOG"
    grep -q "^mount --bind /proc $TARGET/proc\$" "$STUB_LOG"
}

@test "a failed rebuild keeps the old image, names what will and won't boot, gives the command and exits 2" {
    running_system
    export STUB_DRACUT_FAIL=1
    rollback_it
    [ "$status" -eq 2 ] || { echo "$output" >&2; return 1; }
    grep -q 'original 6.2-new' "$LAMBOOT_ETC_ROOT/boot/initrd-6.2-new"
    [[ "$output" == *"WON'T BOOT"*"6.2-new"* ]]
    [[ "$output" == *"will boot: 6.1-old"* ]]
    [[ "$output" == *"dracut --force /boot/initrd-6.2-new 6.2-new"* ]]
    [[ "$output" != *"Rollback complete"* ]]
    cmp "$LAMBOOT_ETC_ROOT/etc/fstab" "$dir/fstab.pre-rewrite"
    [[ "$output" == *"isn't complete: First repair"*"Only then: Reboot, with the firmware in Legacy/CSM mode as it is now"* ]]
    [[ "$output" != *"ok: Reboot"* ]]
}

@test "without dracut an affected image is reported, not passed over" {
    running_system
    rm "$LAMBOOT_ETC_ROOT/usr/bin/dracut" "$BATS_TEST_TMPDIR/stubs/dracut"
    command -v dracut >/dev/null && skip "this machine has dracut"
    rollback_it
    [ "$status" -eq 2 ]
    [[ "$output" == *"WON'T BOOT"*"6.2-new"* ]]
}

# mkconfig_standin: writes a menu of the kernels /boot holds, as grub-mkconfig does.
mkconfig_standin() {
    cat > "$BATS_TEST_TMPDIR/stubs/grub2-mkconfig" <<'X'
#!/bin/bash
printf '%s\n' "grub2-mkconfig $*" >> "$STUB_LOG"
[[ -z "${STUB_MKCONFIG_FAIL:-}" ]] || exit 1
for k in "${STUB_CHROOT_ROOT:-$LAMBOOT_ETC_ROOT}"/boot/vmlinuz-*; do
    printf "menuentry 'Linux %s' {\n\tlinux /boot/%s root=x\n\tinitrd /boot/initrd-%s\n}\n" \
        "${k##*/vmlinuz-}" "${k##*/}" "${k##*/vmlinuz-}"
done > "${STUB_CHROOT_ROOT:-}$2"
X
    chmod +x "$BATS_TEST_TMPDIR/stubs/grub2-mkconfig"
}

# menu_of VERSION...
menu_of() {
    local v
    for v in "$@"; do
        printf "menuentry 'Linux %s' {\n\tlinux /boot/vmlinuz-%s root=x\n\tinitrd /boot/initrd-%s\n}\n" "$v" "$v" "$v"
    done > "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
}

@test "a menu that names only removed kernels is made again" {
    running_system
    mkconfig_standin
    menu_of 5.9-gone
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    ! grep -q 5.9-gone "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    grep -q 'vmlinuz-6.2-new' "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    [ -z "$(ls "$LAMBOOT_ETC_ROOT"/boot/grub2/*.lamboot-new 2>/dev/null)" ]
}

@test "a menu that lacks an installed kernel is made again" {
    running_system
    mkconfig_standin
    menu_of 6.1-old
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q 'vmlinuz-6.2-new' "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
}

@test "when the menu can't be made the old one stays, and the rollback exits 2 with the command" {
    running_system
    mkconfig_standin
    export STUB_MKCONFIG_FAIL=1
    menu_of 5.9-gone
    cp "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg" "$BATS_TEST_TMPDIR/menu"
    rollback_it
    [ "$status" -eq 2 ] || { echo "$output" >&2; return 1; }
    cmp "$BATS_TEST_TMPDIR/menu" "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    [[ "$output" == *"THE BOOT MENU ISN'T RIGHT"*"grub2-mkconfig -o /boot/grub2/grub.cfg"* ]]
    [[ "$output" != *"Rollback complete"* ]]
    [[ "$output" == *"isn't complete: First repair"* && "$output" != *"ok: Reboot"* ]]
}

@test "a menu that fits isn't touched" {
    running_system
    mkconfig_standin
    menu_of 6.1-old 6.2-new
    cp "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg" "$BATS_TEST_TMPDIR/menu"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp "$BATS_TEST_TMPDIR/menu" "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    ! grep -q '^grub2-mkconfig' "$STUB_LOG"
}

@test "a saved default that names a removed entry is cleared" {
    running_system
    mkconfig_standin
    menu_of 6.1-old 6.2-new
    printf '# GRUB Environment Block\nsaved_entry=Linux 5.9-gone\n' > "$LAMBOOT_ETC_ROOT/boot/grub2/grubenv"
    printf '#!/bin/bash\nprintf "%%s\\n" "grub-editenv $*" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/grub-editenv"
    chmod +x "$BATS_TEST_TMPDIR/stubs/grub-editenv"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^grub-editenv $LAMBOOT_ETC_ROOT/boot/grub2/grubenv unset saved_entry\$" "$STUB_LOG"
}

@test "from live media the menu is made inside the converted system" {
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK" STUB_UUID_DEVICE="${DISK}1"
    migrate_converted_disk "$DISK"
    system "$TARGET"
    mkconfig_standin
    : > "$TARGET/usr/bin/grub2-mkconfig"; chmod +x "$TARGET/usr/bin/grub2-mkconfig"
    printf 'linux /boot/vmlinuz-5.9-gone\n' > "$TARGET/boot/grub2/grub.cfg"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^chroot $TARGET grub2-mkconfig -o /boot/grub2/grub.cfg.lamboot-new\$" "$STUB_LOG"
    grep -q 'vmlinuz-6.2-new' "$TARGET/boot/grub2/grub.cfg"
}

# Fedora's menu reads /boot/loader/entries.
@test "loader entries of removed and new kernels are made right with kernel-install" {
    running_system
    printf 'blscfg\n' > "$LAMBOOT_ETC_ROOT/boot/grub2/grub.cfg"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot/loader/entries"
    printf 'linux /vmlinuz-5.9-gone\ninitrd /initrd-5.9-gone\n' > "$LAMBOOT_ETC_ROOT/boot/loader/entries/m-5.9-gone.conf"
    printf 'linux /vmlinuz-6.1-old\ninitrd /initrd-6.1-old $tuned_initrd\n' > "$LAMBOOT_ETC_ROOT/boot/loader/entries/m-6.1-old.conf"
    printf '#!/bin/bash\nprintf "%%s\\n" "kernel-install $*" >> "$STUB_LOG"\n' > "$BATS_TEST_TMPDIR/stubs/kernel-install"
    chmod +x "$BATS_TEST_TMPDIR/stubs/kernel-install"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q '^kernel-install remove 5.9-gone$' "$STUB_LOG"
    grep -q '^kernel-install add 6.2-new /boot/vmlinuz-6.2-new$' "$STUB_LOG"
    ! grep -q '^kernel-install .*6.1-old' "$STUB_LOG"
}

@test "a kdump initrd that waits for the ESP is named" {
    running_system
    cp "$LAMBOOT_ETC_ROOT/boot/initrd-6.2-new" "$LAMBOOT_ETC_ROOT/boot/initrd-6.2-new-kdump"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"crash dumps won't work"*"/boot/initrd-6.2-new-kdump"* ]]
}

@test "a dry run says that a saved default naming a removed entry is cleared, and leaves it" {
    running_system
    mkconfig_standin
    menu_of 6.1-old 6.2-new
    printf '# GRUB Environment Block\nsaved_entry=Linux 5.9-gone\nnext_entry=Linux 6.1-old\n' > "$LAMBOOT_ETC_ROOT/boot/grub2/grubenv"
    cp "$LAMBOOT_ETC_ROOT/boot/grub2/grubenv" "$BATS_TEST_TMPDIR/env"
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"would clear GRUB's saved_entry, which names an entry that is gone (Linux 5.9-gone)"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" != *"next_entry"* && "$output" != *"it is cleared"* ]]
    cmp "$LAMBOOT_ETC_ROOT/boot/grub2/grubenv" "$BATS_TEST_TMPDIR/env"
}

@test "a dry run that would make the menu again says a saved default may be cleared with it" {
    running_system
    mkconfig_standin
    menu_of 5.9-gone
    printf '# GRUB Environment Block\nsaved_entry=Linux 5.9-gone\n' > "$LAMBOOT_ETC_ROOT/boot/grub2/grubenv"
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"would clear GRUB's saved_entry if the new menu no longer has its entry (Linux 5.9-gone)"* ]] || { echo "$output" >&2; return 1; }
}

@test "a dry run names the unmount of the ESP the run removes" {
    running_system
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"would exec: umount $LAMBOOT_ETC_ROOT/boot/efi"* ]] || { echo "$output" >&2; return 1; }
    [ -e "$ESP_MOUNTED" ]
}

@test "from live media a dry run names what it would remove from the converted system" {
    export STUB_BACKING_DISKS="$ROOTDISK" STUB_ROOT_SOURCE="$ROOTDISK" STUB_UUID_DEVICE="${DISK}1"
    migrate_converted_disk "$DISK"
    system "$TARGET"
    mkdir -p "$TARGET/etc/systemd/system"
    : > "$TARGET/etc/systemd/system/lamboot-migrate-boot-entry.service"
    printf 'aaaa EFI/lamboot/x.efi\n' > "$dir/esp-added.txt"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"would remove from the ESP the files to-uefi added"* ]] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"would remove $TARGET/etc/systemd/system/"* ]] || { echo "$output" >&2; return 1; }
}

@test "an initrd that waits for the converted table's PARTUUID is rebuilt too" {
    running_system
    printf 'x lib/dracut/hooks/initqueue/finished/devexists-\\x2fdev\\x2fdisk\\x2fby-partuuid\\x2faaaaaaaa-0000-4000-8000-000000000001.sh\n' \
        >> "$LAMBOOT_ETC_ROOT/boot/initrd-6.1-old"
    rollback_it
    [ "$status" -eq 0 ]
    grep -q 'rebuilt 6.1-old' "$LAMBOOT_ETC_ROOT/boot/initrd-6.1-old"
}

@test "a dry run names the initrd and builds nothing, and the plan says it" {
    running_system
    migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Will rebuild:"* ]]
    [[ "$output" == *"would rebuild /boot/initrd-6.2-new"* ]]
    [[ "$output" != *"would rebuild /boot/initrd-6.1-old"* ]]
    ! grep -q '^dracut ' "$STUB_LOG"
    [ -e "$ESP_MOUNTED" ]
}
