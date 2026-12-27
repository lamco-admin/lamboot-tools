#!/usr/bin/env bats
# lab finding LABR-04: lamboot-nvram as a normal user whose PATH has no sbin
# directory said it needed efibootmgr although /usr/sbin/efibootmgr exists. The
# shell tools append the sbin directories to PATH; so does lamboot-nvram now.
# The stand-in "sbin" is a directory of the test's own, named through
# with-admin-dirs.py, and PATH holds only symlinks to what the tool needs, so
# the host's real efibootmgr is never reached.

load support/helpers

bats_require_minimum_version 1.5.0

setup() {
    FIXDIR="$BATS_TEST_DIRNAME/fixtures/small/nvram-clone384"
    WRAP="$FIXDIR/with-admin-dirs.py"
    NVRAM="$BATS_TEST_DIRNAME/../tools/lamboot-nvram"
    lbt_isolate_env
    SBIN="$BATS_TEST_TMPDIR/sbin"; PLAIN="$BATS_TEST_TMPDIR/plain"
    mkdir -p "$SBIN" "$PLAIN"
    for b in python3 cat sh env; do ln -s "$(command -v $b)" "$PLAIN/$b"; done
    PY="$(command -v python3)"
    printf '#!/bin/sh\ncat "%s"\n' "$FIXDIR/efibootmgr-v-clone384.txt" > "$SBIN/efibootmgr"
    printf '#!/bin/sh\necho\n' > "$SBIN/lsblk"
    chmod +x "$SBIN/efibootmgr" "$SBIN/lsblk"
}

@test "a PATH with no sbin directory: inventory finds efibootmgr in sbin and exits 0" {
    run --separate-stderr env PATH="$PLAIN" "$PY" "$WRAP" "$SBIN" inventory
    [ "$status" -eq 0 ]
    [[ "$output" == *"Boot0003"* ]]
    [[ "$stderr" != *"need efibootmgr"* ]]
}

@test "efibootmgr missing everywhere: exit 7, the program is named with its package for every family" {
    rm "$SBIN/efibootmgr"
    run --separate-stderr env PATH="$PLAIN" "$PY" "$WRAP" "$SBIN" inventory
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"efibootmgr isn't installed"* ]]
    [[ "$stderr" == *"efibootmgr"* ]]
    [[ "$stderr" == *"sudo apt install efibootmgr"* || "$stderr" == *"sudo dnf install efibootmgr"* \
       || "$stderr" == *"sudo zypper install efibootmgr"* || "$stderr" == *"sudo pacman -S efibootmgr"* ]]
}

@test "efibootmgr missing: --json carries the same text in the finding" {
    rm "$SBIN/efibootmgr"
    run --separate-stderr env PATH="$PLAIN" "$PY" "$WRAP" "$SBIN" inventory --json
    [ "$status" -eq 7 ]
    printf '%s' "$output" | jq -e '.findings[0].message | contains("efibootmgr isn'"'"'t installed")' >/dev/null
}

@test "clean as a normal user reads the same way: the sbin lookup applies to every subcommand" {
    run --separate-stderr env PATH="$PLAIN" "$PY" "$WRAP" "$SBIN" clean
    [ "$status" -eq 0 ] || [ "$status" -eq 3 ]
    [[ "$stderr" != *"need efibootmgr"* ]]
}

@test "lsblk missing: the dangling check says so with util-linux, and the run goes on" {
    rm "$SBIN/lsblk"
    run --separate-stderr env PATH="$PLAIN" "$PY" "$WRAP" "$SBIN" inventory
    [ "$status" -eq 0 ]
    [[ "$output" == *"lsblk isn't installed"* ]]
    [[ "$output" == *"util-linux"* ]]
}
