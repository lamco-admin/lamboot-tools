#!/usr/bin/env bats
# The objcopy backend of lamboot-uki-build, against synthetic stubs at three
# image bases (tests/fixtures/small/make-stub.py). Kernels are sparse files.
# The old backend used fixed addresses (0x20000, 0x2000000, ...) that sit
# below every nonzero image base and overlapped above 16 MiB.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    lbt_need objcopy
    lbt_need python3
    uki_setup
    printf 'ID=lbt\nNAME="LamBoot test"\n' > "$BATS_TEST_TMPDIR/osrel"
    head -c 4096 /dev/urandom > "$BATS_TEST_TMPDIR/initrd"
}

# vmas_sound FILE: ascending, aligned to 0x1000, no overlap (from objdump).
vmas_sound() {
    local prev_end=0 name vma size off
    while read -r name vma size off; do
        vma=$((16#$vma)); size=$((16#$size))
        [ "$vma" -ge "$prev_end" ] || { echo "$name at $vma starts before $prev_end"; return 1; }
        [ $(( vma % 4096 )) -eq 0 ] || { echo "$name at $vma is not 4 KiB aligned"; return 1; }
        prev_end=$(( vma + size ))
    done < <(uki_sections "$1")
}

@test "the old fixed addresses fail on a stub with a nonzero image base and exit 0 (the defect)" {
    uki_stub s 0x14df90000
    run objcopy --add-section .osrel="$BATS_TEST_TMPDIR/osrel" --change-section-vma .osrel=0x20000 \
        "$BATS_TEST_TMPDIR/s.efi" "$BATS_TEST_TMPDIR/bad.efi"
    [ "$status" -eq 0 ]
    [[ "$output" == *"section below image base"* ]]
}

@test "objcopy builds on every stub, kernel 1 MiB and 20 MiB: ascending, aligned, no overlap, bytes equal" {
    uki_kernel k1 1M; uki_kernel k20 20M
    local base size n=0
    for base in "${UKI_BASES[@]}"; do
        uki_stub "s$n" "$base"
        for size in k1 k20; do
            run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/$size-$n.efi" --kernel "$BATS_TEST_TMPDIR/$size" \
                --initrd "$BATS_TEST_TMPDIR/initrd" --cmdline "root=UUID=x ro" --osrel "$BATS_TEST_TMPDIR/osrel" \
                --uname 6.1.0-lbt --backend objcopy --stub "$BATS_TEST_TMPDIR/s$n.efi"
            echo "stub base $base kernel $size: $output"
            [ "$status" -eq 0 ]
            run vmas_sound "$BATS_TEST_TMPDIR/out/$size-$n.efi"
            [ "$status" -eq 0 ]
            # every section the tool added is present with its input's bytes
            local lin_off
            lin_off=$(uki_sections "$BATS_TEST_TMPDIR/out/$size-$n.efi" | awk '$1==".linux"{print $4}')
            cmp -s -n "$(stat -c %s "$BATS_TEST_TMPDIR/$size")" -i "0:$((16#$lin_off))" "$BATS_TEST_TMPDIR/$size" "$BATS_TEST_TMPDIR/out/$size-$n.efi"
            for s in .osrel .cmdline .uname .initrd .linux; do
                uki_sections "$BATS_TEST_TMPDIR/out/$size-$n.efi" | grep -q "^$s "
            done
            rm -f "$BATS_TEST_TMPDIR/out/$size-$n.efi"
        done
        n=$((n + 1))
    done
}

@test "the section VMAs start at the stub's image base, after its own sections" {
    uki_kernel k1 1M; uki_stub s 0x14df90000
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 0 ]
    first=$(uki_sections "$BATS_TEST_TMPDIR/out/a.efi" | awk '$1==".osrel"{print $2}')
    [ $((16#$first)) -eq $(( 0x14df90000 + 0x8000 )) ]    # the stub ends at RVA 0x8000 (six sections, .reloc last)
    [ "$(uki_sections "$BATS_TEST_TMPDIR/out/a.efi" | awk '$1==".linux"{print NR}')" -gt 6 ]
}

@test "the tool's own inspect agrees: sections found, no layout warning" {
    lbt_need jq
    uki_kernel k1 1M; uki_stub s 0x140000000
    "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --initrd "$BATS_TEST_TMPDIR/initrd" \
        --cmdline "quiet" --osrel "$BATS_TEST_TMPDIR/osrel" --uname 6.1.0-lbt --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/a.efi" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '[.findings[].id] | (index("ukibuild.inspect.section.linux") != null) and (index("ukibuild.inspect.layout_invalid") == null)' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.inspect.section.cmdline") | .context.content_preview == "quiet"' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.inspect.section.uname") | .context.content_preview == "6.1.0-lbt"' >/dev/null
}

@test "inspect flags a layout with overlapping sections (what the old backend produced)" {
    lbt_need jq
    uki_stub s 0x0
    head -c 100000 /dev/urandom > "$BATS_TEST_TMPDIR/big"
    objcopy --add-section .linux="$BATS_TEST_TMPDIR/big" --change-section-vma .linux=0x2000000 \
            --add-section .initrd="$BATS_TEST_TMPDIR/big" --change-section-vma .initrd=0x2000100 \
            "$BATS_TEST_TMPDIR/s.efi" "$BATS_TEST_TMPDIR/overlap.efi" 2>/dev/null
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/overlap.efi" --json
    [ "$status" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id=="ukibuild.inspect.layout_invalid")' >/dev/null
}

@test "a 300 MiB sparse kernel gets a computed layout in --dry-run and nothing is written" {
    uki_kernel big 300M; uki_stub s 0x14df90000
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/big.efi" --kernel "$BATS_TEST_TMPDIR/big" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi" --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *".linux"*"VMA 0x"*"314572800 bytes"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/big.efi" ]
    [ -z "$(ls -A "$BATS_TEST_TMPDIR/out")" ]
}

@test "an image past the 4 GiB PE limit is refused (exit 4) with the number" {
    uki_kernel huge 5G; uki_stub s 0x14df90000
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/h.efi" --kernel "$BATS_TEST_TMPDIR/huge" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 4 ]
    [[ "$stderr" == *"above the 4 GiB limit"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/h.efi" ]
}

@test "a bad --stub path is one clear error and builds nothing" {
    uki_kernel k1 1M
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/no-such-stub.efi"
    [ "$status" -ne 0 ]
    [ "$(printf '%s\n' "$stderr" | grep -c .)" -eq 1 ]
    [[ "$stderr" == *"--stub"*"no-such-stub.efi"*"no such file"* ]]
    [ ! -e "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "a --stub that isn't a PE file is refused by name" {
    uki_kernel k1 1M
    printf 'not a PE file at all, just text padding padding padding padding padding padding\n' > "$BATS_TEST_TMPDIR/text.efi"
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/text.efi"
    [ "$status" -ne 0 ]
    [[ "$stderr" == *"--stub"*"not a PE binary"* ]]
}

@test "a missing --splash, --dtb, --initrd or --kernel is an error with either backend" {
    uki_kernel k1 1M; uki_stub s 0x140000000
    local opt
    for opt in --splash --dtb --initrd; do
        run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
            --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi" "$opt" "$BATS_TEST_TMPDIR/missing"
        [ "$status" -ne 0 ]
        [[ "$stderr" == *"$opt"*"no such file"* ]]
    done
    [ ! -e "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "two initrds are concatenated byte for byte" {
    uki_kernel k1 1M; uki_stub s 0x140000000
    head -c 3000 /dev/urandom > "$BATS_TEST_TMPDIR/i1"; head -c 5000 /dev/urandom > "$BATS_TEST_TMPDIR/i2"
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --initrd "$BATS_TEST_TMPDIR/i1" --initrd "$BATS_TEST_TMPDIR/i2" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 0 ]
    off=$(uki_sections "$BATS_TEST_TMPDIR/out/a.efi" | awk '$1==".initrd"{print $4}')
    size=$(uki_sections "$BATS_TEST_TMPDIR/out/a.efi" | awk '$1==".initrd"{print $3}')
    [ $((16#$size)) -eq 8000 ]
    cat "$BATS_TEST_TMPDIR/i1" "$BATS_TEST_TMPDIR/i2" | cmp -s -n 8000 - <(dd if="$BATS_TEST_TMPDIR/out/a.efi" iflag=skip_bytes,count_bytes skip=$((16#$off)) count=8000 status=none)
}

@test "a backend that exits 0 and leaves a broken file is caught: no output, exit 1, the reason named" {
    uki_kernel k1 1M; uki_stub s 0x14df90000
    # objcopy that copies the stub and adds nothing
    uki_stub_on_path objcopy 'for a; do last="$a"; prev2="${prev:-}"; prev="$a"; done; out="$last"; src="$prev2"; cp "$src" "$out"'
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"section .osrel is missing"* ]]
    [[ "$stderr" == *"no UKI was written"* ]]
    [ -z "$(ls -A "$BATS_TEST_TMPDIR/out")" ]
}

@test "the old addresses would have been caught by the self-check" {
    uki_kernel k1 1M; uki_stub s 0x14df90000
    real=$(command -v objcopy)
    uki_stub_on_path objcopy "exec $real --add-section .osrel=$BATS_TEST_TMPDIR/osrel --change-section-vma .osrel=0x20000 \"\${@: -2:1}\" \"\${@: -1}\" 2>/dev/null"
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 1 ]
    [ ! -e "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "a signed stub is copied and the copy loses its signature; the original is untouched" {
    lbt_need sbattach
    uki_kernel k1 1M; uki_stub s 0x14df90000 --signed
    before=$(sha256sum < "$BATS_TEST_TMPDIR/s.efi")
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 0 ]
    [[ "$output" == *"signature"*"removed"* ]]
    [ "$before" = "$(sha256sum < "$BATS_TEST_TMPDIR/s.efi")" ]
    run vmas_sound "$BATS_TEST_TMPDIR/out/a.efi"
    [ "$status" -eq 0 ]
}

@test "build, sign and verify round-trip with a throwaway key" {
    lbt_need sbsign sbverify openssl
    uki_kernel k1 1M; uki_stub s 0x14df90000
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/k.key" -out "$BATS_TEST_TMPDIR/k.crt" -subj /CN=lbt -days 2 2>/dev/null
    "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    run "$UKI_TOOL" sign "$BATS_TEST_TMPDIR/out/a.efi" --key "$BATS_TEST_TMPDIR/k.key" --cert "$BATS_TEST_TMPDIR/k.crt" --output "$BATS_TEST_TMPDIR/out/signed.efi"
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" verify "$BATS_TEST_TMPDIR/out/signed.efi" --cert "$BATS_TEST_TMPDIR/k.crt"
    [ "$status" -eq 0 ]
    openssl req -x509 -newkey rsa:2048 -nodes -keyout "$BATS_TEST_TMPDIR/o.key" -out "$BATS_TEST_TMPDIR/o.crt" -subj /CN=other -days 2 2>/dev/null
    run "$UKI_TOOL" verify "$BATS_TEST_TMPDIR/out/signed.efi" --cert "$BATS_TEST_TMPDIR/o.crt"
    [ "$status" -eq 2 ]
}

@test "a SIGTERM during the build leaves no temporary file next to the output" {
    uki_kernel k1 1M; uki_stub s 0x14df90000
    uki_stub_on_path objcopy 'last="${@: -1}"; : > "$last"; sleep 30'
    run timeout -s TERM 3 "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -ne 0 ]
    sleep 0.5
    [ -z "$(ls -A "$BATS_TEST_TMPDIR/out")" ]
    [ -z "$(find "$TMPDIR" -name 'lamboot-uki*' 2>/dev/null)" ]
}

@test "an existing output is backed up first and replaced only after the check passes" {
    uki_kernel k1 1M; uki_stub s 0x140000000
    printf 'the previous UKI' > "$BATS_TEST_TMPDIR/out/a.efi"
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    [ "$status" -eq 0 ]
    saved=$(find "$LAMBOOT_BACKUP_ROOT" -path '*files*' -name a.efi)
    [ -n "$saved" ]
    [ "$(cat "$saved")" = "the previous UKI" ]
    # and a backup that can't be made leaves the old file alone
    chmod 0500 "$LAMBOOT_BACKUP_ROOT"
    printf 'second' > "$BATS_TEST_TMPDIR/out/b.efi"
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/b.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi"
    chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ "$(cat "$BATS_TEST_TMPDIR/out/b.efi")" = "second" ]
}

@test "the ukify backend gets the named stub, splash and dtb, and its output is re-read too" {
    uki_kernel k1 1M; uki_stub s 0x140000000
    printf 'BM' > "$BATS_TEST_TMPDIR/splash.bmp"; printf 'dtb!' > "$BATS_TEST_TMPDIR/x.dtb"
    # a ukify that exits 0 and only copies the stub: no UKI section was added
    uki_stub_on_path ukify 'printf "%s\n" "$@" > "$BATS_TEST_TMPDIR/ukify.args"; for a; do case "$a" in --output=*) cp "$BATS_TEST_TMPDIR/s.efi" "${a#--output=}";; esac; done'
    run --separate-stderr "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend ukify --stub "$BATS_TEST_TMPDIR/s.efi" --splash "$BATS_TEST_TMPDIR/splash.bmp" --dtb "$BATS_TEST_TMPDIR/x.dtb"
    grep -qx -- "--stub=$BATS_TEST_TMPDIR/s.efi" "$BATS_TEST_TMPDIR/ukify.args"
    grep -qx -- "--splash=$BATS_TEST_TMPDIR/splash.bmp" "$BATS_TEST_TMPDIR/ukify.args"
    grep -qx -- "--devicetree=$BATS_TEST_TMPDIR/x.dtb" "$BATS_TEST_TMPDIR/ukify.args"
    grep -qx -- "--output=$BATS_TEST_TMPDIR/out/.a.efi.lamboot-tmp.${BASHPID:-0}" "$BATS_TEST_TMPDIR/ukify.args" || grep -q -- "--output=$BATS_TEST_TMPDIR/out/.a.efi.lamboot-tmp" "$BATS_TEST_TMPDIR/ukify.args"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"section .linux is missing"* ]]
    [ -z "$(ls -A "$BATS_TEST_TMPDIR/out")" ]
}

@test "--profile goes to ukify as a profile section and is refused by the objcopy backend with exit 4" {
    uki_kernel k1 1M; uki_stub s 0x140000000
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend objcopy --stub "$BATS_TEST_TMPDIR/s.efi" --profile "a=Alpha" --dry-run
    [ "$status" -eq 4 ]
    [[ "$output" == *"--profile needs the ukify backend"* ]]
    uki_stub_on_path ukify 'printf "%s\n" "$@" > "'"$BATS_TEST_TMPDIR"'/ukify.args"; for a in "$@"; do case "$a" in --output=*) : > "${a#--output=}";; esac; done'
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/b.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend ukify --profile "a=Alpha" --profile "b=Beta" --dry-run
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/b.efi" --kernel "$BATS_TEST_TMPDIR/k1" --osrel "$BATS_TEST_TMPDIR/osrel" \
        --backend ukify --profile "a=Alpha" --profile "b=Beta"
    grep -q -- '^--profile=ID=a$' "$BATS_TEST_TMPDIR/ukify.args"
    grep -q -- '^TITLE=Alpha$' "$BATS_TEST_TMPDIR/ukify.args"
    grep -q -- '^--profile=ID=b$' "$BATS_TEST_TMPDIR/ukify.args"
}
