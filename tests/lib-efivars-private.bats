#!/usr/bin/env bats
# A tool that wrote a VM's variables into a directory of its own reads them
# there, as root too; the environment can't name that directory.

setup() {
    REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    LIB="$REPO/lib/lamboot-toolkit-lib.sh"
    DIR="$BATS_TEST_TMPDIR/private"
    mkdir -p "$DIR"
    G=4c414d42-4f4f-5400-0000-000000000001
    printf '\x07\x00\x00\x00\x02' > "$DIR/LamBootState-$G"
    printf '\x07\x00\x00\x00\x03\x02\x01\x00' > "$DIR/LamBootVersion-$G"
}

@test "as root, the tool's own private directory is read by both readers" {
    run bash -c 'source "$1"; _lamboot_is_root() { return 0; }; LAMBOOT_EFIVARS_PRIVATE_DIR="$2"; lamboot_efivar_u8 LamBootState; echo; lamboot_running_version' _ "$LIB" "$DIR"
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == 2 ]]
    [[ "${lines[1]}" == 1.2.3 ]]
}

@test "one inherited from the environment is dropped" {
    run env LAMBOOT_EFIVARS_PRIVATE_DIR="$DIR" bash -c 'source "$1"; printf "[%s]" "$LAMBOOT_EFIVARS_PRIVATE_DIR"' _ "$LIB"
    [[ "$output" == *"[]" ]]
}
