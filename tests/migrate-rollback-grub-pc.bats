#!/usr/bin/env bats
# On Debian, Ubuntu and their derivatives the conversion removes grub-pc, so
# rollback installs it again.

load fixtures/small/migrate-harness/helpers

setup() {
    migrate_setup
    DISK=$(migrate_fake_disk vda a1b2c3d4)
    export STUB_ROOT_SOURCE="$DISK" STUB_BACKING_DISKS="$DISK"
    mkdir -p "$LAMBOOT_ETC_ROOT/etc"
    printf 'ID=debian\n' > "$LAMBOOT_ETC_ROOT/etc/os-release"
    export PC="$BATS_TEST_TMPDIR/pc-installed" SEL="$BATS_TEST_TMPDIR/selections"
    local s="$BATS_TEST_TMPDIR/stubs"
    cat > "$s/dpkg" <<'STUB'
#!/bin/bash
printf '%s\n' "dpkg $*" >> "$STUB_LOG"
case "$2" in
    grub-pc) if [[ -e "$PC" ]]; then echo 'Status: install ok installed'; else echo 'Status: deinstall ok config-files'; fi ;;
    grub-efi-amd64) [[ -e "$PC" ]] && exit 1; echo 'Status: install ok installed' ;;
esac
STUB
    cat > "$s/apt-get" <<'STUB'
#!/bin/bash
printf '%s\n' "apt-get $*" >> "$STUB_LOG"
printf '%s\n' "apt-env ${DEBIAN_FRONTEND:-unset}" >> "$STUB_LOG"
if [[ " $* " == *" -s "* ]]; then
    printf '%b\n' "${STUB_SIM:-Remv grub-efi-amd64 [2.12]\nInst grub-pc (2.12)\nConf grub-pc (2.12)}"
    exit "${STUB_RC_sim:-0}"
fi
echo 'apt says what it does'
[[ -z "${STUB_APT_WRITES:-}" ]] || head -c 1048576 /dev/zero | /usr/bin/dd of="$STUB_APT_WRITES" conv=notrunc status=none
[[ "${STUB_RC_apt:-0}" == 0 ]] || exit "$STUB_RC_apt"
: > "$PC"
STUB
    printf '#!/bin/bash\ncat >> "$SEL"\n' > "$s/debconf-set-selections"
    printf '#!/bin/bash\necho "* grub-pc/install_devices: /dev/disk/by-id/gone-disk"\n' > "$s/debconf-show"
    chmod +x "$s"/*
    dir=$(migrate_to_uefi_backup "$DISK")
    record yes no
    export STUB_PTTYPE=gpt STUB_EFIBOOTMGR_FAIL=1
}

record() {
    printf 'format 1\ngrub_pc %s\ngrub_efi_amd64 %s\ninstall_devices /dev/disk/by-id/gone-disk\n' "$1" "$2" > "$dir/grub-pc.txt"
}

rollback_it() { migrate_run_stdin "restore-running-disk" rollback --backup-dir "$dir" "$@"; }
installed() { grep -q '^apt-get install -y .*grub-pc$' "$STUB_LOG"; }

@test "the backup records grub-pc and its install device" {
    : > "$PC"
    run bash -c 'source "$1"; grubpc_record "$2"; cat "$2/grub-pc.txt"' _ "$MIG_TOOL" "$BATS_TEST_TMPDIR"
    [[ "$output" == *"grub_pc yes"*"grub_efi_amd64 no"*"install_devices /dev/disk/by-id/gone-disk"* ]] || { echo "$output" >&2; return 1; }
}

@test "rollback installs grub-pc after the disk is restored, onto that disk, without a question" {
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    installed || { echo "$output" >&2; return 1; }
    [ "$(grep -n -m1 '^dd .*of='"$DISK" "$STUB_LOG" | cut -d: -f1)" -lt "$(grep -n -m1 '^apt-get' "$STUB_LOG" | cut -d: -f1)" ]
    grep -qx "grub-pc grub-pc/install_devices multiselect $DISK" "$SEL"
    grep -qx 'apt-env noninteractive' "$STUB_LOG"
    [[ "$output" == *"apt says what it does"* && "$output" == *"Inst grub-pc"* ]]
}

@test "a machine that never had grub-pc doesn't get it" {
    record no yes
    rollback_it
    [ "$status" -eq 0 ]
    ! grep -q '^apt-get' "$STUB_LOG"
    # The same backup saying it was there does install it.
    record yes no
    rm -f "$dir/ROLLBACK.log" "$STUB_LOG.sgp"
    rollback_it
    installed || { echo "$output" >&2; return 1; }
}

@test "a backup without the record says what's unknown and prints the command" {
    rm "$dir/grub-pc.txt"
    rollback_it
    [ "$status" -eq 0 ]
    ! grep -q '^apt-get' "$STUB_LOG"
    [[ "$output" == *"doesn't record whether"*"apt-get install grub-pc"* ]] || { echo "$output" >&2; return 1; }
}

@test "apt is not run when it would remove anything else" {
    export STUB_SIM='Remv grub-efi-amd64 [2.12]\nRemv linux-image-amd64 [6.1]\nInst grub-pc (2.12)'
    rollback_it
    [ "$status" -eq 0 ]
    ! installed
    [[ "$output" == *"would also remove linux-image-amd64"*"debconf-set-selections"* ]] || { echo "$output" >&2; return 1; }
}

@test "grub-efi-amd64 stays when it was there before the conversion" {
    record yes yes
    rollback_it
    [ "$status" -eq 0 ]
    ! installed
    [[ "$output" == *"would also remove grub-efi-amd64"* ]] || { echo "$output" >&2; return 1; }
}

@test "a failing apt leaves the rollback done, with the restored boot code put back" {
    export STUB_RC_apt=100 STUB_APT_WRITES="$DISK"
    rollback_it
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    cmp -n 1048576 "$DISK" "$dir/mbr-raw.bin"
    [[ "$output" == *"grub-pc is NOT installed"*"apt-get install grub-pc"*"stay installed"*"Rollback complete"* ]] || { echo "$output" >&2; return 1; }
}

@test "from live media grub-pc goes into the target, not the live system" {
    : > "$BATS_TEST_TMPDIR/dev/live"
    export STUB_BACKING_DISKS="$BATS_TEST_TMPDIR/dev/live" STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/dev/live"
    migrate_converted_disk "$DISK"
    printf 'ID=debian\n' > "$TARGET/etc/os-release"
    printf '#!/bin/bash\nprintf "%%s\\n" "chroot $*" >> "$STUB_LOG"\nshift\nexec "$@"\n' > "$BATS_TEST_TMPDIR/stubs/chroot"
    chmod +x "$BATS_TEST_TMPDIR/stubs/chroot"
    migrate_run_stdin "rollback" rollback --backup-dir "$dir"
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    grep -q "^chroot $TARGET env .*apt-get install -y .*grub-pc$" "$STUB_LOG" || { cat "$STUB_LOG" >&2; return 1; }
    grep -q "^mount --bind /dev $TARGET/dev" "$STUB_LOG"
    grep -q "^umount $TARGET/dev" "$STUB_LOG"
}

@test "a dry run says grub-pc would be installed and runs no install" {
    migrate_run rollback --backup-dir "$dir" --dry-run
    [ "$status" -eq 0 ] || { echo "$output" >&2; return 1; }
    [[ "$output" == *"Will install:  grub-pc"*"would install grub-pc again"* ]] || { echo "$output" >&2; return 1; }
    ! grep -q '^apt-get' "$STUB_LOG"
}

@test "the help says rollback installs grub-pc again" {
    run bash "$MIG_TOOL" help rollback
    [[ "$output" == *"grub-pc"* ]]
}

@test "status says grub-pc is still missing after a rollback" {
    echo done > "$dir/ROLLBACK.log"
    migrate_run status --disk "$DISK"
    [[ "$output" == *"grub-pc isn't installed"* ]] || { echo "$output" >&2; return 1; }
}

os_release() { printf '%b\n' "$1" > "$LAMBOOT_ETC_ROOT/etc/os-release"; }
problem() { bash -c 'source "$1"; grubpc_plan_problem "$2" "$3"' _ "$MIG_TOOL" "$(printf '%b' "$1")" "${2:-yes}"; }

@test "Ubuntu, Mint, Pop, elementary and Kali get grub-pc back" {
    for os in 'ID=ubuntu\nID_LIKE=debian' 'ID=linuxmint\nID_LIKE="ubuntu debian"' 'ID=pop\nID_LIKE="ubuntu debian"' \
        'ID=elementary\nID_LIKE=ubuntu' 'ID=kali\nID_LIKE=debian'; do
        os_release "$os"
        rm -f "$PC" "$STUB_LOG.sgp" "$dir/ROLLBACK.log"; : > "$STUB_LOG"
        rollback_it
        installed || { echo "$os: $output" >&2; return 1; }
    done
}

@test "a system without apt is left alone whatever the record says" {
    os_release 'ID=fedora\nID_LIKE="rhel centos"'
    rollback_it
    [ "$status" -eq 0 ]
    ! grep -q '^apt-get' "$STUB_LOG"
    os_release 'ID=ubuntu\nID_LIKE=debian'
    rm -f "$STUB_LOG.sgp" "$dir/ROLLBACK.log"
    rollback_it
    installed
}

# The four plans below are apt's own, simulated against the archives of
# Debian 13, Ubuntu 26.04 and Proxmox VE 9 on 2026-12-26.
@test "updates pending on Debian upgrade the UEFI GRUB packages in step with the swap" {
    run problem 'Remv grub-efi-amd64 [2.12-9+deb13u3]\nInst grub-efi-amd64-unsigned [2.12-9+deb13u3] (2.12-9+deb13u4) []\nInst grub-efi-amd64-bin [2.12-9+deb13u3] (2.12-9+deb13u4) []\nInst grub-pc-bin [2.12-9+deb13u3] (2.12-9+deb13u4) []\nInst grub2-common [2.12-9+deb13u3] (2.12-9+deb13u4) []\nInst grub-common [2.12-9+deb13u3] (2.12-9+deb13u4) [grub-efi-amd64-signed:amd64 ]\nInst grub-efi-amd64-signed [1+2.12+9+deb13u3] (1+2.12+9+deb13u4)\nInst grub-pc (2.12-9+deb13u4)'
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

@test "Ubuntu's grub-pc brings grub-gfxpayload-lists back with it" {
    run problem 'Inst grub-gfxpayload-lists (0.7build3) []\nRemv grub-efi-amd64 [2.14-2ubuntu1] [grub-efi-amd64-signed:amd64 ]\nInst grub-pc (2.14-2ubuntu2.1)'
    [ -z "$output" ] || { echo "$output" >&2; return 1; }
}

@test "Proxmox VE's own GRUB package is never removed" {
    export STUB_SIM='Remv proxmox-grub [2.12-9+pmx4]\nRemv grub-efi-amd64 [2.12-9+pmx4]\nInst grub-pc (2.12-9+pmx4)'
    rollback_it
    [ "$status" -eq 0 ]
    ! installed
    [[ "$output" == *"would also remove proxmox-grub"* ]] || { echo "$output" >&2; return 1; }
}

@test "nothing beyond the swap is accepted" {
    [ "$(problem 'Inst grub-efi-amd64-signed (1+2.12)')" = "install grub-efi-amd64-signed" ]
    [ "$(problem 'Inst shim-signed [1.0] (1.1)')" = "install or change shim-signed" ]
    [ "$(problem 'Remv grub-efi-amd64-signed [1+2.12]')" = "remove grub-efi-amd64-signed" ]
    [ "$(problem 'Inst grub-efi-amd64 [2.12] (2.13)')" = "install or change grub-efi-amd64" ]
    [ "$(problem 'Remv grub-efi-amd64 [2.12]' no)" = "remove grub-efi-amd64" ]
}

@test "a half-configured grub-pc is recorded as there, so rollback restores it" {
    printf '#!/bin/bash\n[[ "$2" == grub-pc ]] && echo "Status: install ok half-configured"\n' > "$BATS_TEST_TMPDIR/stubs/dpkg"
    run bash -c 'source "$1"; rm "$2/grub-pc.txt"; grubpc_record "$2"; cat "$2/grub-pc.txt"' _ "$MIG_TOOL" "$dir"
    [[ "$output" == *"grub_pc yes"* ]] || { echo "$output" >&2; return 1; }
}
