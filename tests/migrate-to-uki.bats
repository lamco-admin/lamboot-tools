#!/usr/bin/env bats
# lamboot-migrate to-uki: a guarded sequence over lamboot-uki-build. It checks
# the system, saves the ESP, writes --cmdline when asked, has lamboot-uki-build
# build, sign and place the image, and verifies what appeared. The BLS entries
# the system boots now are never touched, so they stay as the fallback.
# lamboot-uki-build is a stand-in that logs its arguments.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    export MIG_ESP="$ESP" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$ESP"
    mkdir -p "$ESP/loader/entries" "$ESP/EFI/Linux"
    printf 'title Old\nlinux /vmlinuz\n' > "$ESP/loader/entries/old.conf"
    cat > "$BATS_TEST_TMPDIR/stubs/lamboot-uki-build" <<'STUB'
#!/bin/bash
printf 'lamboot-uki-build %s\n' "$*" >> "$STUB_LOG"
case "$1" in
    install)
        # The real one plans and exits before it writes anything.
        if [[ " $* " == *" --dry-run "* ]]; then
            echo "info: DRY-RUN: would put the image in EFI/Linux" >&2
            exit "${STUB_UKI_PLAN_RC:-0}"
        fi
        [[ -z "${STUB_UKI_RC:-}" ]] || exit "$STUB_UKI_RC"
        esp="" ver=6.12.0-test
        while [[ $# -gt 0 ]]; do case "$1" in --esp) esp="$2"; shift ;; --kernel) ver="$2"; shift ;; esac; shift; done
        mkdir -p "$esp/EFI/Linux"
        printf 'uki for %s\n' "$ver" > "$esp/EFI/Linux/${STUB_UKI_NAME:-machine}-$ver.efi" ;;
    verify) exit "${STUB_UKI_VERIFY_RC:-0}" ;;
    inspect) echo "sections: .linux .osrel .initrd" ;;
    install-hook)
        # The real one's dry run names each file it would write and its source.
        [[ -z "${STUB_HOOK_RC:-}" ]] || { echo "error: can't tell the distro family" >&2; exit "$STUB_HOOK_RC"; }
        src="${LAMBOOT_ETC_ROOT%/*}/hook.src" dest="$LAMBOOT_ETC_ROOT/etc/kernel/postinst.d/zz-lamboot-uki"
        printf '#!/bin/sh\n# the packaged hook\n' > "$src"
        if [[ " $* " == *" --dry-run "* ]]; then echo "info: DRY-RUN: would write $dest from $src" >&2; exit 0; fi
        mkdir -p "${dest%/*}" && cp "$src" "$dest" ;;
esac
exit 0
STUB
    chmod +x "$BATS_TEST_TMPDIR/stubs/lamboot-uki-build"
    # A recording stand-in for every way the tool could restart the machine.
    for n in systemctl reboot shutdown poweroff halt kexec; do
        printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >> "$STUB_LOG"\n' "$n" > "$BATS_TEST_TMPDIR/stubs/$n"
        chmod +x "$BATS_TEST_TMPDIR/stubs/$n"
    done
}

@test "to-uki builds, signs and places the image through lamboot-uki-build and says where it is" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --key /k/db.key --cert /k/db.crt </dev/null
    echo "$stderr" >&2
    [ "$status" -eq 0 ]
    grep -q "^lamboot-uki-build install --esp $ESP --kernel 6.12.0-test --key /k/db.key --cert /k/db.crt" "$STUB_LOG"
    [ -f "$ESP/EFI/Linux/machine-6.12.0-test.efi" ]
    [[ "$output$stderr" == *"machine-6.12.0-test.efi"* ]]
}

@test "the ESP is saved and verified before lamboot-uki-build runs" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 0 ]
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'lamboot-to-uki-*')
    [ -n "$dir" ]
    [ -d "$dir/esp" ]
    [ -f "$dir/SUCCESS.flag" ]
}

@test "the boot entries the system uses now are untouched" {
    before=$(cat "$ESP/loader/entries/old.conf"; sha256sum "$ESP/EFI/fedora/shimx64.efi")
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$ESP/loader/entries/old.conf"; sha256sum "$ESP/EFI/fedora/shimx64.efi")" == "$before" ]
    ! grep -q '^efibootmgr .*\(-B\|-c\|-o\)' "$STUB_LOG"
}

@test "with a certificate the image that appeared is verified with it" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --key /k/db.key --cert /k/db.crt </dev/null
    [ "$status" -eq 0 ]
    grep -q "^lamboot-uki-build verify $ESP/EFI/Linux/machine-6.12.0-test.efi --cert /k/db.crt" "$STUB_LOG"
}

@test "a failing verification is exit 2 and says the image is on the ESP" {
    export STUB_UKI_VERIFY_RC=4
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --key /k/db.key --cert /k/db.crt </dev/null
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"didn't verify"* ]]
}

@test "without a certificate the image is inspected and the run says it is unsigned" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 0 ]
    grep -q "^lamboot-uki-build inspect $ESP/EFI/Linux/machine-6.12.0-test.efi" "$STUB_LOG"
    [[ "$stderr" == *"not signed by this run"* ]]
}

@test "a failing install leaves the old entries and exits with lamboot-uki-build's own code" {
    export STUB_UKI_RC=4
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 4 ]
    [ ! -e "$ESP/EFI/Linux/machine-6.12.0-test.efi" ]
    [ -f "$ESP/loader/entries/old.conf" ]
}

@test "an image that is already current is exit 3 with a note, not a failure" {
    export STUB_UKI_RC=3
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 3 ]
    [[ "$stderr" == *"already current"* ]]
}

@test "--cmdline is written to /etc/kernel/cmdline before the image is built, and the old file is saved" {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/kernel"
    printf 'root=/dev/old\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --cmdline 'root=UUID=x quiet' </dev/null
    [ "$status" -eq 0 ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline")" = "root=UUID=x quiet" ]
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'lamboot-to-uki-*')
    [ "$(cat "$dir/kernel-cmdline.pre")" = "root=/dev/old" ]
}

@test "--dry-run runs the checks, prints the plan and writes nothing" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/Linux/machine-6.12.0-test.efi" ]
    ! grep -q '^lamboot-uki-build install' "$STUB_LOG" || grep -q 'DRY-RUN' <<<"$stderr"
    [ -z "$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -type f)" ]
}

@test "a BIOS system is exit 6 and nothing is run" {
    export MIG_FIRMWARE=bios
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki </dev/null
    [ "$status" -eq 6 ]
    ! grep -q '^lamboot-uki-build' "$STUB_LOG"
}

@test "a system without lamboot-uki-build is exit 7" {
    rm "$BATS_TEST_TMPDIR/stubs/lamboot-uki-build"
    PATH="$BATS_TEST_TMPDIR/stubs:/usr/bin:/bin"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki </dev/null
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"lamboot-uki-build"* ]]
}

@test "--key without --cert, and --cert without --key, are usage errors" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --key /k/db.key </dev/null
    [ "$status" -eq 1 ]
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --cert /k/db.crt </dev/null
    [ "$status" -eq 1 ]
}

@test "the options of to-uki belong to to-uki" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-lamboot --kernel 6.12 </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"--kernel belongs to to-uki"* ]]
}

# A machine with an id, so a rollback can tell its images from others.
uki_machine() {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc"
    printf '%s\n' 0123456789abcdef0123456789abcdef > "$LAMBOOT_ETC_ROOT/etc/machine-id"
    export STUB_UKI_NAME=0123456789abcdef0123456789abcdef
}

to_uki() { run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test "$@" </dev/null; echo "$stderr" >&2; }

uki_rollback() {
    local dir
    dir=$(find "$LAMBOOT_BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name 'lamboot-to-uki-*' | sort | tail -n 1)
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" rollback --backup-dir "$dir" --yes </dev/null
    echo "$stderr" >&2
}

HOOK_REL=etc/kernel/postinst.d/zz-lamboot-uki

@test "to-uki sets up the kernel-update hook, and says so before and after" {
    to_uki
    [ "$status" -eq 0 ]
    [ -f "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
    grep -qx 'lamboot-uki-build install-hook --yes' "$STUB_LOG"
    [ "$(grep -c 'Kernel updates will rebuild and install the image' <<< "$stderr")" -eq 2 ]
    [ -s "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
}

@test "the plan shows the command line it keeps and names words meant for one boot" {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/kernel"
    printf 'root=UUID=x single systemd.unit=rescue.target quiet\nrootflags=subvol=root\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    to_uki --dry-run
    [[ "$stderr" == *"Command line of the image (from /etc/kernel/cmdline): root=UUID=x single systemd.unit=rescue.target quiet rootflags=subvol=root"* ]]
    [[ "$stderr" == *"would stay: single systemd.unit=rescue.target."* ]]
    rm "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    to_uki --dry-run
    [[ "$stderr" == *"Command line of the image (from the running boot, to be saved in /etc/kernel/cmdline): "* ]]
}

@test "a dry run names the hook step and writes no hook" {
    to_uki --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"Kernel updates will rebuild and install the image"* ]]
    [ ! -e "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
}

@test "the key and options of the run are saved where the hook reads them" {
    mkdir -p "$BATS_TEST_TMPDIR/k"
    printf -- '-----BEGIN ENCRYPTED PRIVATE KEY-----\n' > "$BATS_TEST_TMPDIR/k/db.key"
    : > "$BATS_TEST_TMPDIR/k/db.crt"; printf 'x\n' > "$BATS_TEST_TMPDIR/k/pass"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    printf 'key = /old.key\nengine_note = kept\n' > "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf"
    to_uki --key "$BATS_TEST_TMPDIR/k/db.key" --cert "$BATS_TEST_TMPDIR/k/db.crt" --passphrase "file:$BATS_TEST_TMPDIR/k/pass" --keep 2
    [ "$status" -eq 0 ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf")" = "engine_note = kept
key = $BATS_TEST_TMPDIR/k/db.key
cert = $BATS_TEST_TMPDIR/k/db.crt
passphrase = file:$BATS_TEST_TMPDIR/k/pass
keep = 2" ]
}

@test "a key nobody can unlock at an update gets no hook: said before and after, exit 2" {
    mkdir -p "$BATS_TEST_TMPDIR/k"
    printf -- '-----BEGIN ENCRYPTED PRIVATE KEY-----\n' > "$BATS_TEST_TMPDIR/k/db.key"
    : > "$BATS_TEST_TMPDIR/k/db.crt"
    PW=x to_uki --key "$BATS_TEST_TMPDIR/k/db.key" --cert "$BATS_TEST_TMPDIR/k/db.crt" --passphrase env:PW
    [ "$status" -eq 2 ]
    [ ! -e "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf" ]
    [ "$(grep -c "Kernel updates won't reach the image" <<< "$stderr")" -eq 2 ]
    [[ "$stderr" == *"to-uki --kernel NEW-VERSION"* ]]
}

# The first firmware entry, as efibootmgr -v prints it, and the files behind it.
first_entry() {
    mkdir -p "$ESP/EFI/debian" "$ESP/EFI/systemd"
    : > "$ESP/EFI/debian/shimx64.efi"
    printf 'x grub_dl_load x' > "$ESP/EFI/debian/grubx64.efi"
    export STUB_EFIBOOTMGR="BootCurrent: 0001\nBootOrder: 0001,0000\nBoot0000* UiApp\tFvFile(462caa21)\nBoot0001* os\tHD(1,GPT,abc)/File($1)"
}

@test "a machine that starts GRUB is told nothing starts the image, with the commands, exit 2" {
    uki_machine
    first_entry '\\EFI\\debian\\shimx64.efi'
    to_uki --dry-run
    [[ "$stderr" == *"Nothing on this machine will start the image"*"GRUB"* ]]
    to_uki
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"--create-only --bootnum 0002 "*"--loader '\\EFI\\Linux\\$STUB_UKI_NAME-6.12.0-test.efi' && sudo efibootmgr --bootnext 0002"* ]]
    [[ "$stderr" == *"efibootmgr --bootorder 0002,0001,0000"* ]]
    ! grep -q '^efibootmgr .*\(--create\|--bootnext\|--bootorder\|-c \|-o \)' "$STUB_LOG"
}

@test "a firmware entry that starts this kernel's own image counts, another kernel's doesn't" {
    uki_machine
    first_entry "\\\\EFI\\\\Linux\\\\$STUB_UKI_NAME-6.12.0-test.efi"
    to_uki
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"Nothing on this machine"* ]]
    first_entry "\\\\EFI\\\\Linux\\\\$STUB_UKI_NAME-5.0.efi"
    to_uki
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"one fixed image"* ]]
}

@test "a machine that starts systemd-boot is not told that" {
    first_entry '\\EFI\\systemd\\systemd-bootx64.efi'
    to_uki
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"Nothing on this machine"* && "$stderr" != *"Can't tell"* ]]
}

# bootctl list as systemd 263 prints it, with $1 marked as the default.
boot_default() {
    printf '#!/bin/bash\nprintf "        title: A (1)\\n           id: other.efi\\n        title: B (rolling) (default)\\n           id: %s\\n" "%s"\n' '%s' "$1" > "$BATS_TEST_TMPDIR/stubs/bootctl"
    chmod +x "$BATS_TEST_TMPDIR/stubs/bootctl"
}

@test "another entry that systemd-boot starts first is named, with the line that changes it, exit 2" {
    uki_machine
    first_entry '\\EFI\\systemd\\systemd-bootx64.efi'
    boot_default arch-linux.efi
    to_uki
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"systemd-boot starts arch-linux.efi by default"* ]]
    [[ "$stderr" == *"default $STUB_UKI_NAME-*"* ]]
    boot_default "$STUB_UKI_NAME-6.12.0-test.efi"
    export STUB_UKI_RC=3
    to_uki
    [ "$status" -eq 3 ]
    [[ "$stderr" != *"by default"* ]]
}

@test "a system with no hook form is told the same, exit 2" {
    export STUB_HOOK_RC=7
    to_uki
    [ "$status" -eq 2 ]
    [[ "$stderr" == *"Kernel updates won't reach the image"*"can't tell the distro family"* ]]
}

@test "a hook of the person's own is left as it is, and rollback leaves it too" {
    uki_machine; : > "$ESP/vmlinuz"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/kernel/postinst.d"
    printf 'mine\n' > "$LAMBOOT_ETC_ROOT/$HOOK_REL"
    to_uki
    [ "$status" -eq 2 ]
    ! grep -q '^lamboot-uki-build install-hook --yes' "$STUB_LOG"
    uki_rollback
    [ "$status" -eq 0 ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/$HOOK_REL")" = mine ]
}

@test "rollback removes what to-uki set up, after two runs too, and nothing else" {
    uki_machine; : > "$ESP/vmlinuz"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    printf 'keep = 9\n' > "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf"
    : > "$ESP/EFI/Linux/$STUB_UKI_NAME-5.0.efi"
    : > "$ESP/EFI/Linux/other.efi"
    to_uki --keep 2
    [ "$status" -eq 0 ]
    export STUB_UKI_RC=3
    sleep 1
    to_uki
    [ "$status" -eq 3 ]
    # An image the hook built at an update goes with the rest.
    : > "$ESP/EFI/Linux/$STUB_UKI_NAME-7.0.efi"
    uki_rollback
    [ "$status" -eq 0 ]
    [ ! -e "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
    [ ! -e "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline" ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf")" = 'keep = 9' ]
    [ "$(cd "$ESP/EFI/Linux" && echo *)" = "$STUB_UKI_NAME-5.0.efi other.efi" ]
    assert_no_destructive_call
}

@test "after a rollback a new run starts its own record, and a second rollback lists each hook once" {
    uki_machine; : > "$ESP/vmlinuz"
    to_uki
    sleep 1
    to_uki --keep 2
    uki_rollback
    [ "$status" -eq 0 ]
    sleep 1
    to_uki
    [ "$status" -eq 0 ]
    uki_rollback
    [ "$status" -eq 0 ]
    [ "$(grep -c 'Will remove:   the kernel hook' <<< "$stderr")" -eq 1 ]
    [ ! -e "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
}

@test "rollback names a firmware entry that still points at a removed image" {
    uki_machine; : > "$ESP/vmlinuz"
    to_uki
    first_entry "\\\\EFI\\\\Linux\\\\$STUB_UKI_NAME-6.12.0-test.efi"
    uki_rollback
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"efibootmgr --delete-bootnum --bootnum 0001"* ]]
    assert_no_destructive_call
}

@test "rollback is refused when nothing else would start the machine" {
    uki_machine
    rm -rf "$ESP/EFI/fedora" "$LAMBOOT_ETC_ROOT/boot/grub"
    to_uki
    uki_rollback
    [ "$status" -eq 4 ]
    [ -f "$ESP/EFI/Linux/$STUB_UKI_NAME-6.12.0-test.efi" ]
    [ -f "$LAMBOOT_ETC_ROOT/$HOOK_REL" ]
}

@test "--reboot restarts only after the image is there, and --yes answers the word, and only that does" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --reboot --yes </dev/null
    [ "$status" -eq 0 ]
    grep -qx 'systemctl reboot' "$STUB_LOG"
    # The word is the only thing that restarts it: without --yes and with no word, it doesn't.
    : > "$STUB_LOG"
    run --separate-stderr bash -c 'bash "$@" <&-' _ "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --reboot
    ! grep -q '^\(systemctl\|reboot\|shutdown\|poweroff\|halt\|kexec\)' "$STUB_LOG"
}

@test "a dry run asks lamboot-uki-build for its plan and fails where the real run would" {
    export STUB_UKI_PLAN_RC=7
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --dry-run </dev/null
    [ "$status" -eq 7 ]
    grep -q '^lamboot-uki-build install .*--dry-run' "$STUB_LOG"
}

@test "what lamboot-uki-build would refuse is refused before --cmdline is written" {
    export STUB_UKI_PLAN_RC=7
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/kernel"
    printf 'root=/dev/old\n' > "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test --cmdline 'root=UUID=x' </dev/null
    [ "$status" -eq 7 ]
    [ "$(cat "$LAMBOOT_ETC_ROOT/etc/kernel/cmdline")" = "root=/dev/old" ]
    [ ! -e "$ESP/EFI/Linux/machine-6.12.0-test.efi" ]
}

@test "an image signed with the key of uki-build.conf is verified and not called unsigned" {
    mkdir -p "$LAMBOOT_ETC_ROOT/etc/lamboot"
    printf '# keys\nkey = /k/conf.key\ncert = /k/conf.crt  # the db one\n' > "$LAMBOOT_ETC_ROOT/etc/lamboot/uki-build.conf"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 0 ]
    grep -q "^lamboot-uki-build verify $ESP/EFI/Linux/machine-6.12.0-test.efi --cert /k/conf.crt" "$STUB_LOG"
    [[ "$stderr" != *"not signed"* ]]
}

@test "a real run doesn't print the plan it asked for, which reads as if nothing was done" {
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" to-uki --kernel 6.12.0-test </dev/null
    [ "$status" -eq 0 ]
    [[ "$output$stderr" != *"DRY-RUN"* ]]
}
