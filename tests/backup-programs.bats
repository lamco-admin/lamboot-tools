#!/usr/bin/env bats
# lab finding LABR-04 and its sibling in lamboot-backup: every program the tool
# runs is looked up the way the shell library looks (the sbin directories are on
# PATH), and a program that really is missing is named with the package that
# provides it, instead of a wrong reason (a partition "not present", a PARTUUID
# of "none") or a silent skip of a safety check.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    OSREL="$BATS_TEST_TMPDIR/os-release"
    export ESP_SNAPSHOT_OS_RELEASE="$OSREL"
    printf 'ID=debian\n' > "$OSREL"
}

# mirror PROGRAM...: MIRROR is a directory of symlinks to everything in /usr/bin
# and /bin except the named programs, so the host's own copy is out of reach.
mirror() {
    MIRROR="$BATS_TEST_TMPDIR/mirror"; mkdir -p "$MIRROR"
    python3 - "$MIRROR" "$@" <<'PY'
import os, sys
dest, hide = sys.argv[1], set(sys.argv[2:])
for d in ("/usr/bin", "/bin"):
    if not os.path.isdir(d):
        continue
    for n in os.listdir(d):
        if n in hide:
            continue
        link = os.path.join(dest, n)
        if not os.path.lexists(link):
            os.symlink(os.path.join(d, n), link)
PY
}

# without PROGRAM...: the tool runs with that PATH (the stubs directory first).
# Skips when an admin directory holds one, because the tool appends those itself;
# the function-level tests below reset PATH after the library loaded instead.
without() {
    local d p
    for p in "$@"; do
        for d in /usr/local/sbin /usr/sbin /sbin; do
            [ -e "$d/$p" ] && skip "$p is in $d on this host, where the tool looks"
        done
    done
    mirror "$@"
    PATH="$BATS_TEST_TMPDIR/stubs:$MIRROR"
    rm -f "$BATS_TEST_TMPDIR/stubs/$1"
}

@test "the tool puts the sbin directories on PATH, appended, so blkid and sgdisk resolve" {
    [ -d /usr/sbin ] || skip "no /usr/sbin"
    run env PATH=/usr/bin:/bin bash -c 'source "$1"; printf "%s" "$PATH"' _ "$BK_TOOL"
    [ "$status" -eq 0 ]
    [[ "$output" == /usr/bin:/bin:* ]]
    [[ ":$output:" == *":/usr/sbin:"* ]]
}

@test "efibootmgr missing: save exits 7 and names the package for the host's family" {
    without efibootmgr
    backup_run save s1
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"efibootmgr isn't installed"* ]]
    [[ "$stderr" == *"sudo apt install efibootmgr"* ]]
}

@test "efibootmgr missing: restore says the same" {
    without efibootmgr
    printf '{"x":1}\n' > "$BATS_TEST_TMPDIR/s.json"
    backup_run restore "$BATS_TEST_TMPDIR/s.json" --yes
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"efibootmgr isn't installed"* ]]
}

@test "an unknown family gets one command per family" {
    printf 'ID=alpine\n' > "$OSREL"
    without efibootmgr
    backup_run save s1
    [ "$status" -eq 7 ]
    for c in "sudo apt install efibootmgr" "sudo dnf install efibootmgr" "sudo zypper install efibootmgr" "sudo pacman -S efibootmgr"; do
        [[ "$stderr" == *"$c"* ]]
    done
}

@test "the package differs by family" {
    run bash -c 'source "$1"; source "$2"
        printf "ID=fedora\n" > "$3"; export ESP_SNAPSHOT_OS_RELEASE="$3"
        esp_snapshot_install_hint gpg; echo; printf "ID=arch\n" > "$3"; esp_snapshot_install_hint gpg; echo
        printf "ID=opensuse-leap\nID_LIKE=suse\n" > "$3"; esp_snapshot_install_hint virt-fw-vars' _ "$BK_REPO/lib/lamboot-toolkit-lib.sh" "$BK_REPO/lib/lamboot-esp-snapshot.sh" "$OSREL"
    [ "$status" -eq 0 ]
    [[ "$output" == *"sudo dnf install gnupg2"* ]]
    [[ "$output" == *"sudo pacman -S gnupg"* ]]
    [[ "$output" == *"sudo zypper install python3-virt-firmware"* ]]
}

@test "findmnt missing: the ESP's device lookup says findmnt isn't installed, not 'can't tell which partition'" {
    mirror findmnt
    run --separate-stderr bash -c 'source "$1"; PATH="$2"; _esp_device /boot/efi' _ "$BK_TOOL" "$MIRROR"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"findmnt isn't installed"* ]]
    [[ "$stderr" == *"sudo apt install util-linux"* ]]
}

@test "lsblk missing: resolving a partition for --include-entries exits 7 and names util-linux" {
    mirror lsblk
    run --separate-stderr bash -c 'source "$1"; PATH="$2"; _resolve_partition d6c9cd10-8cc7-4904-a071-ad94798cb9ad' _ "$BK_TOOL" "$MIRROR"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"lsblk isn't installed"* ]]
}

@test "blkid missing: a raw image is refused (7) instead of saved with an empty PARTUUID" {
    mirror blkid
    dest="$BATS_TEST_TMPDIR/dest"; mkdir -m 0700 "$dest"
    head -c 4096 /dev/zero > "$BATS_TEST_TMPDIR/img"
    run --separate-stderr bash -c 'source "$1"; source "$2"; PATH="$5"; esp_snapshot_image_save "$3" "$4"' _ "$BK_REPO/lib/lamboot-toolkit-lib.sh" "$BK_REPO/lib/lamboot-esp-snapshot.sh" "$BATS_TEST_TMPDIR/img" "$dest" "$MIRROR"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"blkid isn't installed"* ]]
    [ -z "$(ls -A "$dest")" ]
}

@test "age and gpg missing: --encrypt-to names both packages" {
    mirror age gpg
    mkdir -m 0700 "$BATS_TEST_TMPDIR/d"; mkdir "$BATS_TEST_TMPDIR/esp"
    run --separate-stderr bash -c 'source "$1"; source "$2"; PATH="$5"; unset LAMBOOT_AGE_BIN LAMBOOT_GPG_BIN; esp_snapshot_save "$3" "$4" --encrypt-to age:x' _ "$BK_REPO/lib/lamboot-toolkit-lib.sh" "$BK_REPO/lib/lamboot-esp-snapshot.sh" "$BATS_TEST_TMPDIR/esp" "$BATS_TEST_TMPDIR/d/e" "$MIRROR"
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"sudo apt install age"* ]]
    [[ "$stderr" == *"sudo apt install gpg"* ]]
}
