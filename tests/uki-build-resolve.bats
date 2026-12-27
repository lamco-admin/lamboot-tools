#!/usr/bin/env bats
# lamboot-uki-build build finds its own inputs (U2), refuses a missing
# initramfs, extends the stub's .sbat (U3), skips unchanged rebuilds (U3) and
# finds the aarch64 stub without claiming to have booted one (U4).

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    lbt_need objcopy
    lbt_need python3
    uki_setup
    uki_root
    uki_add_kernel 6.8.12-amd64
}

@test "build --kernel VERSION finds the image and initramfs, and the cmdline comes from /etc/kernel/cmdline" {
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/a.efi"
    [[ "$output" == *"Section .initrd: 131072 bytes"* ]]
    [[ "$output" == *"Kernel cmdline: root=UUID=aaaa ro quiet"* ]]
    [[ "$output" == *"Kernel version: 6.8.12-amd64"* ]]
}

@test "build with no --kernel uses the running kernel and puts the image in the staging directory by default" {
    uki_running 6.8.12-amd64
    run "$DRV" build --root "$ROOT" --stage-dir "$STAGE" --backend objcopy
    [ "$status" -eq 0 ]
    [ -f "$STAGE/$UKI_MID-6.8.12-amd64.efi" ]
    [ "$(stat -c %a "$STAGE")" = 700 ]
}

@test "build refuses a version with no initramfs (exit 4) and passes --no-initrd through" {
    uki_add_kernel 6.8.13-amd64 noinitrd
    run "$DRV" build "$BATS_TEST_TMPDIR/out/b.efi" --kernel 6.8.13-amd64 --root "$ROOT" --backend objcopy
    [ "$status" -eq 4 ]
    [[ "$output" == *"No initramfs found for kernel 6.8.13-amd64"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/b.efi" ]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/b.efi" --kernel 6.8.13-amd64 --root "$ROOT" --backend objcopy --no-initrd
    [ "$status" -eq 0 ]
}

@test "every distro family's initramfs name is found" {
    local v=6.8.12-amd64 n
    rm "$ROOT/boot/initrd.img-$v"
    for n in "boot/initramfs-$v.img" "boot/initrd-$v" "usr/lib/modules/$v/initrd" "boot/$UKI_MID/$v/initrd"; do
        mkdir -p "$ROOT/$(dirname "$n")"; head -c 131072 /dev/urandom > "$ROOT/$n"
        run "$DRV" build "$BATS_TEST_TMPDIR/out/$(basename "$n").efi" --kernel "$v" --root "$ROOT" --backend objcopy
        [ "$status" -eq 0 ]
        [[ "$output" == *"initramfs: $ROOT/$n"* ]]
        rm "$ROOT/$n"
    done
}

@test "with no /etc/kernel/cmdline the running kernel's is used without BOOT_IMAGE= and initrd=, and the tool says so" {
    rm "$ROOT/etc/kernel/cmdline"
    printf 'BOOT_IMAGE=/vmlinuz-6.8 root=UUID=bbbb ro initrd=/initrd quiet\n' > "$BATS_TEST_TMPDIR/proc-cmdline"
    printf 'require_root() { :; }\nUKI_PROC_CMDLINE=%q\n' "$BATS_TEST_TMPDIR/proc-cmdline" > "$BATS_TEST_TMPDIR/o2.sh"
    uki_driver "$BATS_TEST_TMPDIR/o2.sh"
    # --root would skip /proc/cmdline by design, so the tree is the real root's view: name files explicitly
    run "$DRV" build "$BATS_TEST_TMPDIR/out/c.efi" --kernel "$ROOT/boot/vmlinuz-6.8.12-amd64" --uname 6.8.12-amd64 --initrd "$ROOT/boot/initrd.img-6.8.12-amd64" --osrel "$ROOT/etc/os-release" --stub "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub" --backend objcopy
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/c.efi"
    [[ "$output" != *"BOOT_IMAGE"* ]]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/d.efi" --kernel 6.8.12-amd64 --osrel "$ROOT/etc/os-release" --stub "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub" --backend objcopy --dry-run
    [[ "$output" == *"no /etc/kernel/cmdline"* || "$status" -ne 0 ]]
}

@test "unchanged inputs exit 3 without rebuilding; a changed one, or --force, rebuilds" {
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/out/a.efi.inputs.sha256" ]
    h=$(sha256sum < "$BATS_TEST_TMPDIR/out/a.efi")
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    [ "$status" -eq 3 ]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --cmdline 'root=/dev/other'
    [ "$status" -eq 0 ]
    [ "$h" != "$(sha256sum < "$BATS_TEST_TMPDIR/out/a.efi")" ]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --cmdline 'root=/dev/other' --force
    [ "$status" -eq 0 ]
}

@test "--sbat adds lines to the stub's own .sbat section, which stays the only one" {
    run "$DRV" build "$BATS_TEST_TMPDIR/out/s.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --sbat 'uki.lbt,1,LBT,uki,1,https://example.invalid'
    [ "$status" -eq 0 ]
    [ "$(uki_sections "$BATS_TEST_TMPDIR/out/s.efi" | awk '$1 == ".sbat"' | wc -l)" -eq 1 ]
    off=$(uki_sections "$BATS_TEST_TMPDIR/out/s.efi" | awk '$1 == ".sbat" { print $4 }'); off=$((16#$off))
    size=$(uki_sections "$BATS_TEST_TMPDIR/out/s.efi" | awk '$1 == ".sbat" { print $3 }'); size=$((16#$size))
    run dd if="$BATS_TEST_TMPDIR/out/s.efi" bs=1 skip="$off" count="$size" status=none
    [[ "$output" == *"uki.lbt,1,LBT,uki,1,https://example.invalid"* ]]
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/s.efi"
    [[ "$output" != *"layout is not sound"* ]]
}

@test "--sbat that can't fit before the next section is refused with exit 4 and builds nothing" {
    long=$(head -c 5000 /dev/zero | tr '\0' x)
    run "$DRV" build "$BATS_TEST_TMPDIR/out/s.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --sbat "$long"
    [ "$status" -eq 4 ]
    [[ "$output" == *"can't grow"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/s.efi" ]
}

@test "--sbat goes to ukify as --sbat=LINE" {
    uki_stub_on_path ukify 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/ukify.args"; for a in "$@"; do case "$a" in --output=*) : > "${a#--output=}";; esac; done'
    run "$DRV" build "$BATS_TEST_TMPDIR/out/u.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend ukify --sbat 'uki.lbt,1,LBT,uki,1,x' --dry-run
    [ "$status" -eq 0 ]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/u.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend ukify --sbat 'uki.lbt,1,LBT,uki,1,x'
    grep -qx -- '--sbat=uki.lbt,1,LBT,uki,1,x' "$BATS_TEST_TMPDIR/ukify.args"
}

@test "--arch aarch64 finds linuxaa64.efi.stub under the root, and says it isn't lab-verified" {
    python3 "$UKI_MAKE_STUB" "$ROOT/usr/lib/systemd/boot/efi/linuxaa64.efi.stub" --machine arm64
    uki_stub_on_path ukify 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/ukify.args"; for a in "$@"; do case "$a" in --output=*) : > "${a#--output=}";; esac; done'
    run "$DRV" build "$BATS_TEST_TMPDIR/out/aa.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend ukify --arch aarch64
    grep -qx -- "--stub=$ROOT/usr/lib/systemd/boot/efi/linuxaa64.efi.stub" "$BATS_TEST_TMPDIR/ukify.args"
    grep -qx -- '--efi-arch=aa64' "$BATS_TEST_TMPDIR/ukify.args"
    run "$UKI_TOOL" help build
    [[ "$output" == *"NOT lab-verified on aarch64"* ]]
}

@test "--arch aarch64 with no stub fails clearly with exit 7, naming the file and the caveat; objcopy without aarch64 PE support says so" {
    run "$DRV" build "$BATS_TEST_TMPDIR/out/aa.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --arch aarch64
    [ "$status" -eq 7 ]
    [[ "$output" == *"no linuxaa64.efi.stub"* && "$output" == *"not lab-verified"* ]]
    python3 "$UKI_MAKE_STUB" "$ROOT/usr/lib/systemd/boot/efi/linuxaa64.efi.stub" --machine arm64
    uki_stub_on_path objcopy 'if [ "$1" = --info ]; then echo "pei-x86-64"; exit 0; fi; exec /usr/bin/objcopy "$@"'
    run "$DRV" build "$BATS_TEST_TMPDIR/out/aa.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --arch aarch64
    [ "$status" -eq 7 ]
    [[ "$output" == *"can't write aarch64 PE files"* ]]
    run "$DRV" build "$BATS_TEST_TMPDIR/out/aa.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --arch riscv
    [ "$status" -eq 1 ]
}
