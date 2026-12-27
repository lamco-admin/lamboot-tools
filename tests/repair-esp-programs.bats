#!/usr/bin/env bats
# Programs lamboot-repair and lamboot-esp run: a normal PATH lacks the sbin
# directories on Debian, so the library appends them; one that is really
# missing is named with its package. And the help of both tools.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    OSREL="$BATS_TEST_TMPDIR/os-release"
    printf 'ID=debian\n' > "$OSREL"
    export ESP_SNAPSHOT_OS_RELEASE="$OSREL"
}

# mirror NAME...: a PATH directory holding every program but those named.
mirror() {
    MIRROR="$BATS_TEST_TMPDIR/mirror"; mkdir -p "$MIRROR"
    python3 -I - "$MIRROR" "$@" <<'PY'
import os, sys
dest, hide = sys.argv[1], set(sys.argv[2:])
for d in ("/usr/bin", "/bin"):
    for n in os.listdir(d) if os.path.isdir(d) else []:
        link = os.path.join(dest, n)
        if n not in hide and not os.path.lexists(link):
            os.symlink(os.path.join(d, n), link)
PY
}

@test "both tools find fsck.fat and blkid in sbin with only the bin directories on PATH" {
    [ -x /usr/sbin/fsck.fat ] || [ -x /sbin/fsck.fat ] || skip "no fsck.fat in an sbin directory"
    mirror fsck.fat blkid
    for tool in "$RH_REPAIR" "$RH_ESPTOOL"; do
        run bash -c 'PATH="$2"; source "$1"; command -v fsck.fat && command -v blkid' _ "$tool" "$MIRROR"
        [ "$status" -eq 0 ]
    done
}

@test "a missing program the ESP lookup needs exits 7 and names its package" {
    for tool in "$RH_REPAIR:do_repair" "$RH_ESPTOOL:_need_programs"; do
        mirror lsblk
        run --separate-stderr bash -c 'source "$1"; require_root() { :; }; PATH="$2"; "$3"' _ "${tool%:*}" "$MIRROR" "${tool##*:}"
        [ "$status" -eq 7 ]
        [[ "$stderr" == *"lsblk isn't installed"*"sudo apt install util-linux"* ]]
        rm -rf "$MIRROR"
    done
}

@test "a missing fsck.fat is a skip that names dosfstools, not a silent pass" {
    mirror fsck.fat
    run --separate-stderr bash -c 'source "$1"; PATH="$2"; ESP_DEV=/dev/stub-esp1; _diagnose_esp_filesystem; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$RH_REPAIR" "$MIRROR"
    [[ "$output" == *"sudo apt install dosfstools"* ]]
    run --separate-stderr bash -c 'source "$1"; PATH="$2"; ESP_DEV=/dev/stub-esp1; check_filesystem_integrity; printf "%s\n" "${LAMBOOT_FINDING_RECORDS[@]}"' _ "$RH_ESPTOOL" "$MIRROR"
    [[ "$output" == *"sudo apt install dosfstools"* ]]
}

@test "help of an unknown subcommand exits 1 in both tools" {
    for tool in "$RH_REPAIR" "$RH_ESPTOOL"; do
        run --separate-stderr bash "$tool" help frobnicate </dev/null
        [ "$status" -eq 1 ]
        [[ "$stderr" == *"unknown subcommand: frobnicate"* ]]
    done
}

@test "--help, help, help SUB, --version and --dump-registry answer in both tools" {
    for tool in "$RH_REPAIR" "$RH_ESPTOOL"; do
        for a in --help help --version --dump-registry; do
            run bash "$tool" "$a" </dev/null
            [ "$status" -eq 0 ] || { echo "$tool $a: $status"; return 1; }
        done
        names=$(bash "$tool" --dump-registry | jq -r '.subcommands[].name')
        for n in $names; do
            run bash "$tool" help "$n" </dev/null
            [ "$status" -eq 0 ]
            [[ "$output" == *"SYNTAX"* ]]
        done
    done
}

@test "the clean page shows --keep-backups, which the parser accepts" {
    run bash "$RH_ESPTOOL" help clean </dev/null
    [[ "$output" == *"--keep-backups"* ]]
}

@test "the remediation for a missing virt-fw-vars installs it with the family's package manager" {
    printf 'ID=fedora\n' > "$OSREL"
    mirror virt-fw-vars
    : > "$BATS_TEST_TMPDIR/VARS.fd"
    run --separate-stderr bash -c 'source "$1"; PATH="$2"; OPT_NVRAM_FILE="$3"; diagnose_offline_nvram || true; printf "%s\n" "${LAMBOOT_FINDING_ADVICE[@]}"' _ "$RH_REPAIR" "$MIRROR" "$BATS_TEST_TMPDIR/VARS.fd"
    [[ "$output" == *"sudo dnf install python3-virt-firmware"* ]]
}
