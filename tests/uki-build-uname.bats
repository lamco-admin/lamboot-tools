#!/usr/bin/env bats
# The .uname section needs the kernel's version, and a minimal system has no
# file(1) to read it from. The tool reads the version from the x86 bzImage
# header itself (the 2-byte offset at 0x20e, plus 0x200), takes it from the
# version a --kernel VERSION named, or from a vmlinuz-VERSION file name, and
# when it can find none it says so at build time and names the fix, instead of
# leaving the section out in silence and failing later at install.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    uki_setup
    uki_root
    mkdir -p "$BATS_TEST_TMPDIR/out"
    # a host with no file(1): the command exists and fails, like a missing one
    uki_stub_on_path file 'exit 127'
}

# bzimage OUT VERSION: a file with the x86 boot header's magic and version pointer.
bzimage() {
    python3 - "$1" "$2" <<'PY'
import struct, sys
out, ver = sys.argv[1:3]
img = bytearray(1 << 20)
img[0x202:0x206] = b"HdrS"
text = f"{ver} (builder@host) #1 SMP PREEMPT_DYNAMIC".encode() + b"\0"
off = 0x2200
img[off:off + len(text)] = text
struct.pack_into("<H", img, 0x20e, off - 0x200)
open(out, "wb").write(img)
PY
}

uname_of() { run "$UKI_TOOL" inspect "$1"; echo "$output" | grep -oE 'Kernel version: [^[:space:]]+' | head -1; }

@test "the version comes from the bzImage header when file(1) is absent" {
    bzimage "$BATS_TEST_TMPDIR/bz" 6.1.0-lbt
    run --separate-stderr "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/bz" --no-initrd --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    [ "$(uname_of "$BATS_TEST_TMPDIR/out/a.efi")" = "Kernel version: 6.1.0-lbt" ]
    [[ "$stderr" != *"no .uname"* ]]
}

@test "a kernel named by version gets that version as .uname, with no file(1) and no header" {
    uki_add_kernel 6.8.12-amd64
    run --separate-stderr "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    [ "$(uname_of "$BATS_TEST_TMPDIR/out/a.efi")" = "Kernel version: 6.8.12-amd64" ]
}

@test "a vmlinuz-VERSION file name is the version when nothing in the file says" {
    head -c 200000 /dev/urandom > "$BATS_TEST_TMPDIR/vmlinuz-6.9.1-lbt"
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/vmlinuz-6.9.1-lbt" --no-initrd --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    [ "$(uname_of "$BATS_TEST_TMPDIR/out/a.efi")" = "Kernel version: 6.9.1-lbt" ]
}

@test "--uname wins over everything" {
    bzimage "$BATS_TEST_TMPDIR/bz" 6.1.0-lbt
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/bz" --no-initrd --root "$ROOT" --backend objcopy --uname 9.9.9-named
    [ "$status" -eq 0 ]
    [ "$(uname_of "$BATS_TEST_TMPDIR/out/a.efi")" = "Kernel version: 9.9.9-named" ]
}

@test "when no version can be found the build says so, with the fix, and the image is still built" {
    head -c 200000 /dev/urandom > "$BATS_TEST_TMPDIR/kern"
    run --separate-stderr "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/kern" --no-initrd --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/out/a.efi" ]
    [[ "$stderr" == *"no .uname section"* && "$stderr" == *"--uname VERSION"* ]]
}

@test "install UKI.efi accepts an image whose version came from the header" {
    bzimage "$BATS_TEST_TMPDIR/bz" 6.1.0-lbt
    head -c 70000 /dev/urandom > "$BATS_TEST_TMPDIR/initrd"
    run "$DRV" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/bz" --initrd "$BATS_TEST_TMPDIR/initrd" --root "$ROOT" --backend objcopy
    [ "$status" -eq 0 ]
    run "$DRV" install "$BATS_TEST_TMPDIR/out/a.efi" --root "$ROOT" --esp "$ESP" --stage-dir "$STAGE" --config "$BATS_TEST_TMPDIR/empty.conf"
    [ "$status" -eq 0 ]
    [ -f "$ESP/EFI/Linux/$UKI_MID-6.1.0-lbt.efi" ]
}

@test "build --backend ukify without ukify is one prerequisite error (exit 7), not a second complaint about a missing output" {
    uki_add_kernel 6.8.12-amd64
    printf 'command() { if [[ "$1" == -v && "$2" == ukify ]]; then return 1; fi; builtin command "$@"; }\n' > "$BATS_TEST_TMPDIR/noukify.sh"
    uki_driver "$BATS_TEST_TMPDIR/noukify.sh"
    run --separate-stderr "$BATS_TEST_TMPDIR/uki-driver" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend ukify
    [ "$status" -eq 7 ]
    [[ "$stderr" == *"ukify not installed"* ]]
    [[ "$stderr" != *"output not found"* ]]
}
