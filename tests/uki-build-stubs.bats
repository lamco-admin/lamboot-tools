#!/usr/bin/env bats
# The self-check judges the sections the tool adds, and the overlap of those
# with the stub's own, and not the stub's own layout. Debian 12's systemd-boot-efi
# 252 stub declares 512-byte section alignment and has a .sdmagic section at RVA
# 0x19100, which isn't a multiple of 512; the whole of `build` used to fail on
# the stock stub for every kernel. The fixture is a PE header with the table of
# that stub (tests/fixtures/small/make-stub.py --layout bookworm-252), not the
# Debian binary.
#
# Stubs covered here: the synthetic 252 layout above (alignment 0x200, image base 0,
# a section off the alignment), and the default fixture stubs at image bases 0x0,
# 0x140000000 and 0x14df90000 (the 257 stub's shape, alignment 0x1000), in
# uki-build-objcopy.bats. Ukify versions: a stand-in that ends .cmdline and
# .uname with and without a NUL, the 262 form, in uki-build-ukify.bats.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    uki_setup
    mkdir -p "$BATS_TEST_TMPDIR/out"
    uki_stub s252 0x0 --layout bookworm-252 --section-align 0x200
    uki_kernel k1 1M
    printf 'ID=lbt\nNAME="LamBoot test"\n' > "$BATS_TEST_TMPDIR/osrel"
    head -c 70000 /dev/urandom > "$BATS_TEST_TMPDIR/initrd"
}

build252() {
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --initrd "$BATS_TEST_TMPDIR/initrd" --cmdline "root=/dev/x ro" --uname 6.1.0-lbt \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s252.efi" "$@"
}

@test "the stub's own .sdmagic is off the 512-byte alignment, and the fixture says so" {
    run objdump -h "$BATS_TEST_TMPDIR/s252.efi"
    [[ "$output" == *".sdmagic"* && "$output" == *"0000000000019100"* ]]
}

@test "build passes on the 252 stub's layout, with and without --sbat, and the sections it adds are on 512-byte boundaries" {
    build252
    [ "$status" -eq 0 ]
    build252 --force --sbat 'uki.lbt,1,LBT,uki,1,x'
    [ "$status" -eq 0 ]
    while read -r name vma size off; do
        case "$name" in .osrel|.cmdline|.uname|.initrd|.linux) [ $(( vma % 512 )) -eq 0 ] || { echo "$name VMA $vma"; return 1; } ;; esac
    done < <(uki_sections "$BATS_TEST_TMPDIR/out/a.efi" | while read -r n v s o; do echo "$n $((16#$v)) $s $o"; done)
}

@test "inspect of an image built on that stub reports no layout problem (the stub's .sdmagic isn't the UKI's)" {
    build252
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/a.efi" --json
    [ "$status" -eq 0 ]
    [[ "$output" != *"layout_invalid"* ]]
}

@test "a section the tool itself misplaces on that stub still fails the self-check" {
    real=$(command -v objcopy)
    uki_stub_on_path objcopy 'args=(); while [ $# -gt 0 ]; do case "$1" in --change-section-vma) shift; case "$1" in .linux=*) v=${1#.linux=}; args+=(--change-section-vma ".linux=$((v + 0x100))") ;; *) args+=(--change-section-vma "$1") ;; esac ;; *) args+=("$1") ;; esac; shift; done; exec '"$real"' "${args[@]}"'
    build252
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"section .linux"* && "$stderr" == *"512-byte section alignment"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "a tool section that lands on the stub's own section still fails" {
    real=$(command -v objcopy)
    uki_stub_on_path objcopy 'args=(); while [ $# -gt 0 ]; do case "$1" in --change-section-vma) shift; case "$1" in .osrel=*) args+=(--change-section-vma ".osrel=0x19200") ;; *) args+=(--change-section-vma "$1") ;; esac ;; *) args+=("$1") ;; esac; shift; done; exec '"$real"' "${args[@]}"'
    build252
    [ "$status" -eq 1 ]
}
