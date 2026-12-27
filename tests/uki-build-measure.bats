#!/usr/bin/env bats
# PCR 11 prediction (U3): the tool's own computation, checked against an
# independent one written in Python from the published algorithm, and against
# systemd-measure where it is installed.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    lbt_need objcopy
    lbt_need python3
    uki_setup
    uki_root
    uki_add_kernel 6.8.12-amd64
    "$DRV" build "$BATS_TEST_TMPDIR/u.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --sbat 'uki.lbt,1,LBT,uki,1,x'
    printf 'require_root() { :; }\nUKI_MEASURE_TOOL=/nonexistent/systemd-measure\n' > "$BATS_TEST_TMPDIR/own.sh"
    OWN="$BATS_TEST_TMPDIR/own-driver"
    grep -v '^main "\$@"$' "$UKI_TOOL" > "$BATS_TEST_TMPDIR/own.copy"
    printf '#!/bin/bash\nexport LAMBOOT_LIB_DIR=%q\nsource %q\nsource %q\nmain "$@"\n' "$UKI_REPO/lib" "$BATS_TEST_TMPDIR/own.copy" "$BATS_TEST_TMPDIR/own.sh" > "$OWN"
    chmod +x "$OWN"
}

# independent_pcr11 FILE: the stub-end value, then the phases of both chains (a systemd
# initrd: enter-initrd, leave-initrd, sysinit, ready; none: sysinit, ready), from the PE section table.
independent_pcr11() {
    python3 - "$1" <<'PY'
import hashlib, struct, sys
data = open(sys.argv[1], "rb").read()
pe = struct.unpack_from("<I", data, 0x3C)[0]
nsec, optsz = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
secs = {}
for i in range(nsec):
    o = pe + 24 + optsz + 40 * i
    name = data[o:o + 8].rstrip(b"\0").decode()
    vsize, _rva, rawsize, rawptr = struct.unpack_from("<IIII", data, o + 8)
    secs[name] = data[rawptr:rawptr + min(vsize, rawsize)]
h = lambda b: hashlib.sha256(b).digest()
pcr = bytes(32)
for name in (".linux", ".osrel", ".cmdline", ".initrd", ".ucode", ".splash", ".dtb", ".uname", ".sbat", ".pcrpkey"):
    if name in secs:
        pcr = h(pcr + h(name.encode() + b"\0"))
        pcr = h(pcr + h(secs[name]))
print("stub-end", pcr.hex())
stub = pcr
for chain, phases in (("systemd", ("enter-initrd", "leave-initrd", "sysinit", "ready")), ("plain", ("sysinit", "ready"))):
    pcr, label = stub, ""
    for phase in phases:
        pcr = h(pcr + h(phase.encode()))
        label += (":" if label else "") + phase
        print(chain, label, pcr.hex())
PY
}

@test "the tool's own computation equals an independent one, for the value after the stub and after each boot phase" {
    run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/u.efi" --json
    [ "$status" -eq 0 ]
    expected=$(independent_pcr11 "$BATS_TEST_TMPDIR/u.efi")
    got_stub=$(echo "$output" | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.stub_end')
    [ "$got_stub" = "$(echo "$expected" | awk '$1 == "stub-end" { print $2 }')" ]
    got_phases=$(echo "$output" | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.phases[] | "\(.chain) \(.phase) \(.sha256)"')
    [ "$got_phases" = "$(echo "$expected" | awk '$1 != "stub-end"')" ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.source == "own"' >/dev/null
}

@test "systemd-measure, when installed, gives the same values for both chains and no disagreement warning" {
    [ -x /usr/lib/systemd/systemd-measure ] || command -v systemd-measure >/dev/null 2>&1 || skip "systemd-measure not installed"
    run --separate-stderr "$DRV" measure "$BATS_TEST_TMPDIR/u.efi" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.source == "systemd-measure"' >/dev/null
    [ -z "$(echo "$output" | jq -r '.findings[] | select(.id=="ukibuild.measure.disagree") | .id')" ]
    sys=$(echo "$output" | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.phases[] | "\(.chain) \(.phase) \(.sha256)"')
    [ "$sys" = "$(independent_pcr11 "$BATS_TEST_TMPDIR/u.efi" | awk '$1 != "stub-end"')" ]
}

@test "build --measure prints the prediction and stores the post-stub value beside the image" {
    run --separate-stderr "$DRV" build "$BATS_TEST_TMPDIR/m.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --measure
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"PCR 11 (sha256) predicted from"* ]]
    expected=$(independent_pcr11 "$BATS_TEST_TMPDIR/m.efi" | awk '$1 == "stub-end" { print $2 }')
    [ "$(cat "$BATS_TEST_TMPDIR/m.efi.pcr11")" = "sha256:$expected" ]
}

@test "a changed cmdline or initramfs changes the prediction, the same inputs give the same value" {
    a=$("$OWN" measure "$BATS_TEST_TMPDIR/u.efi" --json 2>/dev/null | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.stub_end')
    "$DRV" build "$BATS_TEST_TMPDIR/v.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --sbat 'uki.lbt,1,LBT,uki,1,x' >/dev/null 2>&1
    b=$("$OWN" measure "$BATS_TEST_TMPDIR/v.efi" --json 2>/dev/null | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.stub_end')
    [ "$a" = "$b" ]
    "$DRV" build "$BATS_TEST_TMPDIR/w.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --sbat 'uki.lbt,1,LBT,uki,1,x' --cmdline 'root=/dev/other' >/dev/null 2>&1
    c=$("$OWN" measure "$BATS_TEST_TMPDIR/w.efi" --json 2>/dev/null | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.stub_end')
    [ "$a" != "$c" ]
}

@test "measure of a file that isn't a PE is one clear error" {
    printf 'not a pe' > "$BATS_TEST_TMPDIR/junk"
    run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/junk"
    [ "$status" -ne 0 ]
    run "$UKI_TOOL" measure
    [ "$status" -eq 1 ]
}

# --- LABS-03: which phases a boot extends depends on the initrd -----------------
#
# systemd extends PCR 11 with enter-initrd and leave-initrd only from a systemd
# initrd (systemd-pcrphase-initrd.service has ConditionPathExists=/etc/initrd-release
# and needs systemd in the initrd). Debian's initramfs-tools initrd has none, so
# there PCR 11 goes stub-end, sysinit, ready. The tool prints both chains, says
# which one this image's initrd selects, and says "unknown" when it can't read it.

# cpio_initrd OUT KIND: a newc archive. KIND systemd, dracut-plain, tools (initramfs-tools).
cpio_initrd() {
    python3 - "$1" "$2" <<'PY'
import sys
out, kind = sys.argv[1:3]
files = {"systemd": ["init", "etc/initrd-release", "usr/lib/systemd/systemd", "usr/lib/systemd/systemd-udevd"],
         "dracut-plain": ["init", "etc/initrd-release", "usr/bin/sh"],
         "dot-systemd": ["./init", "./etc/initrd-release", "./usr/lib/systemd/systemd"],
         "early": ["kernel/x86/microcode/AuthenticAMD.bin"],
         "early-modules": ["usr/lib/modules/%d.ko.zst" % i for i in range(40)],
         "tools": ["init", "scripts/local", "usr/lib/systemd/systemd-udevd", "usr/bin/sh"],
         "tools-lib": ["init", "scripts/local", "usr/lib/systemd/systemd-udevd", "usr/lib/systemd/libsystemd-shared-257.so"]}[kind]
buf = b""
for i, name in enumerate(files + ["TRAILER!!!"]):
    n = name.encode() + b"\0"
    data = b"x" * 40 if name != "TRAILER!!!" else b""
    if name.endswith(".ko.zst"):
        data = b"\x28\xb5\x2f\xfd" + b"y" * 36
    if "libsystemd-shared" in name:
        data = b"\x7fELF\0/etc/initrd-release\0/usr/lib/systemd/systemd\0etc/initrd-release\0"
    hdr = b"070701" + b"".join(b"%08X" % v for v in (i + 1, 0o100755, 0, 0, 1, 0, len(data), 0, 0, 0, 0, len(n), 0))
    buf += hdr + n
    buf += b"\0" * (-len(buf) % 4)
    buf += data + b"\0" * (-len(data) % 4)
open(out, "wb").write(buf)
PY
}

build_with() {   # build_with INITRD_FILE: a UKI around it, in u2.efi
    run "$DRV" build "$BATS_TEST_TMPDIR/u2.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --initrd "$1"
    [ "$status" -eq 0 ]
}

measured() { "$OWN" measure "$BATS_TEST_TMPDIR/u2.efi" --json 2>/dev/null | jq -r "$1"; }

@test "an initrd with systemd and /etc/initrd-release selects the systemd chain, and the value of the other chain is still shown" {
    cpio_initrd "$BATS_TEST_TMPDIR/i" systemd
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = systemd ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = systemd ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.phases | length')" -eq 6 ]
}

@test "a cpio inside gzip, behind an uncompressed early cpio (microcode), is read too" {
    cpio_initrd "$BATS_TEST_TMPDIR/early" tools
    cpio_initrd "$BATS_TEST_TMPDIR/main" systemd
    { cat "$BATS_TEST_TMPDIR/early"; gzip -c "$BATS_TEST_TMPDIR/main"; } > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = systemd ]
    { cat "$BATS_TEST_TMPDIR/early"; xz -c "$BATS_TEST_TMPDIR/main"; } > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = systemd ]
}

@test "initramfs-tools style (systemd-udevd, no initrd-release) and dracut without systemd select the plain chain: sysinit, ready" {
    cpio_initrd "$BATS_TEST_TMPDIR/main" tools
    gzip -c "$BATS_TEST_TMPDIR/main" > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = plain ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = plain ]
    cpio_initrd "$BATS_TEST_TMPDIR/i" dracut-plain
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = plain ]
}

@test "a library that only holds the text /etc/initrd-release (libsystemd-shared in Debian's initrd) doesn't select the systemd chain" {
    cpio_initrd "$BATS_TEST_TMPDIR/main" tools-lib
    local z
    for z in cat "gzip -c" "xz -c"; do
        $z "$BATS_TEST_TMPDIR/main" > "$BATS_TEST_TMPDIR/i"
        build_with "$BATS_TEST_TMPDIR/i"
        [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = plain ]
        [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = plain ]
    done
}

# In a UTF-8 locale read takes the newline after the last byte of zstd's magic
# with it, which lost the only match; the loop has to work in both.
@test "zstd behind early archives is read, in a UTF-8 locale and in C, however many compressed modules come first" {
    command -v zstd >/dev/null || skip "zstd not installed"
    local loc early main want
    for early in early early-modules; do
        for main in systemd tools-lib; do
            want=plain; [ "$main" = systemd ] && want=systemd
            cpio_initrd "$BATS_TEST_TMPDIR/early" "$early"
            cpio_initrd "$BATS_TEST_TMPDIR/main" "$main"
            { cat "$BATS_TEST_TMPDIR/early"; head -c 300 /dev/zero; zstd -qc "$BATS_TEST_TMPDIR/main"; } > "$BATS_TEST_TMPDIR/i"
            build_with "$BATS_TEST_TMPDIR/i"
            for loc in C C.UTF-8; do
                echo "$early $main $loc"
                [ "$(LC_ALL=$loc measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = "$want" ]
            done
        done
    done
}

@test "an archive with padding behind it is read by its names, whatever the decompressor's exit status" {
    command -v zstd >/dev/null || skip "zstd not installed"
    local z
    cpio_initrd "$BATS_TEST_TMPDIR/main" systemd
    for z in "zstd -qc" "gzip -c" "xz -c"; do
        { $z "$BATS_TEST_TMPDIR/main"; head -c 509 /dev/zero; } > "$BATS_TEST_TMPDIR/i"
        build_with "$BATS_TEST_TMPDIR/i"
        [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = systemd ]
    done
}

@test "a readable early archive with a main one that can't be read is unknown, not plain" {
    cpio_initrd "$BATS_TEST_TMPDIR/early" early
    { cat "$BATS_TEST_TMPDIR/early"; head -c 8192 /dev/urandom; } > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = unknown ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = both ]
}

@test "names that start with ./ select the systemd chain too" {
    cpio_initrd "$BATS_TEST_TMPDIR/i" dot-systemd
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = systemd ]
}

@test "no initrd at all selects the plain chain" {
    run "$DRV" build "$BATS_TEST_TMPDIR/u2.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --no-initrd
    [ "$status" -eq 0 ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = none ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = plain ]
}

@test "an initrd that can't be read (not a cpio, or compressed with a format that's absent) is unknown and both chains apply" {
    head -c 8192 /dev/urandom > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.initrd')" = unknown ]
    [ "$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')" = both ]
}

@test "the text names both chains and says which applies; the real boot's chain for a plain initrd is stub-end, sysinit, ready" {
    cpio_initrd "$BATS_TEST_TMPDIR/main" tools
    gzip -c "$BATS_TEST_TMPDIR/main" > "$BATS_TEST_TMPDIR/i"
    build_with "$BATS_TEST_TMPDIR/i"
    run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/u2.efi"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"with a systemd initrd"* && "$stderr" == *"without a systemd initrd"* ]]
    [[ "$stderr" == *"this image: no systemd in the initrd, so the second chain applies"* ]]
    expected=$(independent_pcr11 "$BATS_TEST_TMPDIR/u2.efi")
    ready=$(echo "$expected" | awk '$1 == "plain" && $2 == "sysinit:ready" { print $3 }')
    [[ "$stderr" == *"$ready"* ]]
    d=$(measured '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.applies')
    [ "$d" = plain ]
    unknown_build=1
    head -c 8192 /dev/urandom > "$BATS_TEST_TMPDIR/j"
    build_with "$BATS_TEST_TMPDIR/j"
    run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/u2.efi"
    [[ "$stderr" == *"unknown: both chains are shown"* ]]
}

# --- which sections count is the stub's matter, not this host's ----------------
#
# The names each stub holds below are those read from the real stubs of Debian 12
# (252), AlmaLinux 9 (252-79.el9, with the backport), Ubuntu 24.04 (255), Debian
# 13 (257) and Fedora 45 (262).

NAMES_252=".linux .osrel .cmdline .initrd .splash .dtb .pcrsig .pcrpkey"
NAMES_254=".linux .osrel .cmdline .initrd .splash .dtb .uname .sbat .pcrsig .pcrpkey"
NAMES_256=".linux .osrel .cmdline .initrd .ucode .splash .dtb .uname .sbat .pcrsig .pcrpkey"

# image_on VERSION NAMES: an image with .uname, .ucode and .sbat on a stub of that release.
image_on() {
    python3 "$UKI_MAKE_STUB" "$BATS_TEST_TMPDIR/s.stub" --stub-version "$1" --names "$2"
    printf 'ucode-bytes' > "$BATS_TEST_TMPDIR/ucode"
    printf '6.1.0-lbt' > "$BATS_TEST_TMPDIR/uname"
    printf 'MZlinux' > "$BATS_TEST_TMPDIR/linux"
    objcopy --add-section .uname="$BATS_TEST_TMPDIR/uname" --change-section-vma .uname=0x20000 \
        --add-section .ucode="$BATS_TEST_TMPDIR/ucode" --change-section-vma .ucode=0x30000 \
        --add-section .linux="$BATS_TEST_TMPDIR/linux" --change-section-vma .linux=0x40000 \
        "$BATS_TEST_TMPDIR/s.stub" "$BATS_TEST_TMPDIR/s.efi"
}

# stub_end_of NAME...: the value for exactly these sections of s.efi, in this order.
stub_end_of() {
    python3 - "$BATS_TEST_TMPDIR/s.efi" "$@" <<'PY'
import hashlib, struct, sys
data = open(sys.argv[1], "rb").read()
pe = struct.unpack_from("<I", data, 0x3C)[0]
nsec, optsz = struct.unpack_from("<H", data, pe + 6)[0], struct.unpack_from("<H", data, pe + 20)[0]
secs = {}
for i in range(nsec):
    o = pe + 24 + optsz + 40 * i
    vsize, _rva, rawsize, rawptr = struct.unpack_from("<IIII", data, o + 8)
    secs.setdefault(data[o:o + 8].rstrip(b"\0").decode(), data[rawptr:rawptr + min(vsize, rawsize)])
h = lambda b: hashlib.sha256(b).digest()
pcr = bytes(32)
for name in sys.argv[2:]:
    pcr = h(h(pcr + h(name.encode() + b"\0")) + h(secs[name]))
print(pcr.hex())
PY
}

predicted() { echo "$output" | jq -r '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.stub_end'; }

@test "each stub release is predicted with the sections it knows, and no others" {
    local version names want
    while IFS='|' read -r version names want; do
        image_on "$version" "${!names}"
        run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/s.efi" --json
        [ "$status" -eq 0 ]
        # shellcheck disable=SC2086
        [ "$(predicted)" = "$(stub_end_of $want)" ] || { echo "stub $version"; return 1; }
    done <<'ROWS'
252.39-1~deb12u2|NAMES_252|.linux
252-18.el9|NAMES_252|.linux
252-79.el9_9.alma.1|NAMES_254|.linux .uname .sbat
255.4-1ubuntu8.19|NAMES_254|.linux .uname .sbat
256.4|NAMES_256|.linux .ucode .uname .sbat
ROWS
}

@test "a stub that can't be predicted for gets a reason, exit 2 and no value" {
    local version names why
    local EMPTY=".linux"
    while IFS='|' read -r version names why; do
        image_on "$version" "${!names}"
        run --separate-stderr "$OWN" measure "$BATS_TEST_TMPDIR/s.efi" --json
        [ "$status" -eq 2 ] || { echo "stub $version: $status"; return 1; }
        echo "$output" | jq -e --arg why "$why" '.findings[] | select(.id=="ukibuild.measure.unpredictable") | .context.reason | contains($why)' >/dev/null || { echo "$output"; return 1; }
        [ -z "$(predicted)" ]
        [[ ! "$output$stderr" =~ [0-9a-f]{64} ]]
    done <<'ROWS'
|NAMES_252|no systemd version
249.11-0ubuntu3|NAMES_252|before 252
270|NAMES_256|newer than
252.39|EMPTY|can't be read
252.39-1|NAMES_254|isn't the one known
252-18.el9|NAMES_254|isn't the one known
255.4|NAMES_252|isn't the one known
ROWS
}

@test "build --measure stores no value for such a stub, and removes an earlier one" {
    python3 "$UKI_MAKE_STUB" "$ROOT/usr/lib/systemd/boot/efi/linuxx64.efi.stub" --stub-version 249.11
    printf 'sha256:%064d\n' 0 > "$BATS_TEST_TMPDIR/m.efi.pcr11"
    run --separate-stderr "$DRV" build "$BATS_TEST_TMPDIR/m.efi" --kernel 6.8.12-amd64 --root "$ROOT" --backend objcopy --measure
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"can't be predicted"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/m.efi.pcr11" ]
}

@test "systemd-measure older than the stub isn't used, and the output says so" {
    image_on 256.4 "$NAMES_256"
    uki_stub_on_path systemd-measure '[ "$1" = --help ] && { echo "--linux=PATH --uname=PATH --sbat=PATH"; exit 0; }; for i in 1 2 3 4 5 6; do echo "11:sha256=aa"; done'
    run --separate-stderr "$DRV" measure "$BATS_TEST_TMPDIR/s.efi" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.measure.predicted") | (.context.source == "own") and (.message | contains("doesn'"'"'t know .ucode"))' >/dev/null
}

@test "systemd-measure is given only the sections the stub measures" {
    image_on 252.39 "$NAMES_252"
    uki_stub_on_path systemd-measure '[ "$1" = --help ] && { echo "--linux=PATH"; exit 0; }; printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/args"; for i in 1 2 3 4 5 6; do echo "11:sha256=aa"; done'
    run --separate-stderr "$DRV" measure "$BATS_TEST_TMPDIR/s.efi" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.measure.predicted") | .context.source == "systemd-measure"' >/dev/null
    [ "$(grep -v -e '^--phase=' -e '^--bank=' -e '^calculate$' "$BATS_TEST_TMPDIR/args" | cut -d= -f1)" = "--linux" ]
}
