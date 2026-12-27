#!/usr/bin/env bats
# The ukify backend's self-check reads the output by content, not by raw length.
# ukify decides how it ends the text sections: some versions write .cmdline and
# .uname with a terminating NUL as the tool's input files have, and ukify 262
# (Debian forky) writes them without it, one byte shorter. Both are valid and
# must pass; a section that is cut short or holds other bytes must still fail.
#
# The stand-in ukify builds a real PE with objcopy, in ukify's section order,
# so the whole self-check (layout included) runs against it.

bats_require_minimum_version 1.5.0
load fixtures/small/uki-harness/helpers

setup() {
    command -v objcopy >/dev/null 2>&1 || skip "objcopy not installed"
    command -v python3 >/dev/null 2>&1 || skip "python3 not installed"
    uki_setup
    mkdir -p "$BATS_TEST_TMPDIR/out"
    uki_kernel k1 1M; uki_stub s 0x140000000
    printf 'ID=lbt\nNAME="LamBoot test"\n' > "$BATS_TEST_TMPDIR/osrel"
    head -c 4096 /dev/urandom > "$BATS_TEST_TMPDIR/initrd"
    # Knobs, from the environment: FAKE_UKIFY_NUL=1 ends .cmdline and .uname
    # with a NUL; FAKE_UKIFY_OSREL_NUL=1 adds one to .osrel; FAKE_UKIFY_CUT=NAME
    # keeps only 5 bytes of that section; FAKE_UKIFY_FLIP=NAME changes one byte.
    uki_stub_on_path ukify '
out=; linux=; osrel=; cmdline=; uname=; stub=; initrds=()
for a in "$@"; do case "$a" in
    --output=*) out=${a#--output=} ;; --linux=*) linux=${a#--linux=} ;; --os-release=@*) osrel=${a#--os-release=@} ;;
    --cmdline=*) cmdline=${a#--cmdline=} ;; --uname=*) uname=${a#--uname=} ;; --stub=*) stub=${a#--stub=} ;;
    --initrd=*) initrds+=("${a#--initrd=}") ;; esac; done
w=$(mktemp -d); trap "rm -rf $w" EXIT
nul=""; [ "${FAKE_UKIFY_NUL:-0}" = 1 ] && nul="\0"
cp "$osrel" "$w/.osrel"; [ "${FAKE_UKIFY_OSREL_NUL:-0}" = 1 ] && printf "\0" >> "$w/.osrel"
printf "%s$nul" "$cmdline" > "$w/.cmdline"
[ -n "$uname" ] && printf "%s$nul" "$uname" > "$w/.uname"
[ ${#initrds[@]} -gt 0 ] && cat "${initrds[@]}" > "$w/.initrd"
cp "$linux" "$w/.linux"
[ -n "${FAKE_UKIFY_CUT:-}" ] && head -c 5 "$w/${FAKE_UKIFY_CUT}" > "$w/cut" && mv "$w/cut" "$w/${FAKE_UKIFY_CUT}"
[ -n "${FAKE_UKIFY_FLIP:-}" ] && printf "Z" | dd of="$w/${FAKE_UKIFY_FLIP}" bs=1 seek=2 conv=notrunc status=none
vma=$((0x140008000)); args=()
for n in .osrel .cmdline .uname .initrd .linux; do
    [ -f "$w/$n" ] || continue
    args+=(--add-section "$n=$w/$n" --change-section-address "$n=$vma" --set-section-flags "$n=data,readonly")
    sz=$(stat -c %s "$w/$n"); vma=$(( (vma + sz + 0xfff) / 0x1000 * 0x1000 ))
done
objcopy "${args[@]}" "$stub" "$out"'
}

build() {   # build [ENV=VALUE...]: a ukify build into out/a.efi with a command line, an uname and an initrd
    run --separate-stderr env "$@" "$UKI_TOOL" build "$BATS_TEST_TMPDIR/out/a.efi" --kernel "$BATS_TEST_TMPDIR/k1" \
        --osrel "$BATS_TEST_TMPDIR/osrel" --initrd "$BATS_TEST_TMPDIR/initrd" --cmdline "root=UUID=abcd ro quiet" \
        --uname 6.8.12-amd64 --backend ukify --stub "$BATS_TEST_TMPDIR/s.efi"
}

@test "a ukify that ends .cmdline and .uname without a NUL (262) passes the self-check" {
    build FAKE_UKIFY_NUL=0
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "a ukify that ends them with a NUL (the tool's own input form) passes too" {
    build FAKE_UKIFY_NUL=1
    [ "$status" -eq 0 ]
    [ -f "$BATS_TEST_TMPDIR/out/a.efi" ]
}

@test "a ukify that adds a NUL the input doesn't have (.osrel) passes" {
    build FAKE_UKIFY_NUL=0 FAKE_UKIFY_OSREL_NUL=1
    [ "$status" -eq 0 ]
}

@test "a truncated section still fails, with or without a NUL: .cmdline, .uname, .osrel, .initrd, .linux" {
    local name nul
    for nul in 0 1; do
        for name in .cmdline .uname .osrel .initrd .linux; do
            rm -f "$BATS_TEST_TMPDIR/out/a.efi"
            build FAKE_UKIFY_NUL=$nul FAKE_UKIFY_CUT=$name
            [ "$status" -eq 1 ] || { echo "$name cut, nul=$nul: status $status"; return 1; }
            [[ "$stderr" == *"section $name is smaller than its input"* || "$stderr" == *"section $name doesn't hold"* ]] || { echo "$stderr"; return 1; }
            [ ! -e "$BATS_TEST_TMPDIR/out/a.efi" ]
        done
    done
}

@test "a section with other bytes of the same length still fails" {
    local name
    for name in .cmdline .uname .osrel .initrd .linux; do
        build FAKE_UKIFY_NUL=0 FAKE_UKIFY_FLIP=$name
        [ "$status" -eq 1 ] || { echo "$name changed: status $status"; return 1; }
        [[ "$stderr" == *"section $name doesn't hold the bytes of its input"* ]] || { echo "$stderr"; return 1; }
    done
}

@test "inspect reads the ukify-built image's command line" {
    build FAKE_UKIFY_NUL=0
    [ "$status" -eq 0 ]
    run "$UKI_TOOL" inspect "$BATS_TEST_TMPDIR/out/a.efi"
    [[ "$output" == *"root=UUID=abcd ro quiet"* ]]
}
