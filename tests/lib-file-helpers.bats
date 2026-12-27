#!/usr/bin/env bats
# replace_file_atomically and is_pe32plus: two helpers three tools each wrote
# for themselves.

load support/helpers

setup() {
    lbt_isolate_env
    lbt_load_lib
    D="$BATS_TEST_TMPDIR/d"
    mkdir -p "$D"
}

# make_pe FILE [MAGIC_HEX_LE] [LFANEW]: a minimal PE image header.
make_pe() {
    local f="$1" magic="${2:-0b02}" lfa="${3:-128}"
    head -c 512 /dev/zero > "$f"
    printf 'MZ' | dd of="$f" bs=1 seek=0 conv=notrunc status=none
    printf "$(printf '\\x%02x\\x%02x\\x%02x\\x%02x' $((lfa & 255)) $(((lfa >> 8) & 255)) $(((lfa >> 16) & 255)) $(((lfa >> 24) & 255)))" | dd of="$f" bs=1 seek=60 conv=notrunc status=none
    printf 'PE\0\0' | dd of="$f" bs=1 seek="$lfa" conv=notrunc status=none
    printf "\\x${magic:0:2}\\x${magic:2:2}" | dd of="$f" bs=1 seek=$((lfa + 24)) conv=notrunc status=none
}

# ── replace_file_atomically ───────────────────────────────────────────────

@test "replace_file_atomically puts the new content in place and leaves no temporary file" {
    printf 'old\n' > "$D/fstab"
    printf 'new\n' > "$D/new"
    replace_file_atomically "$D/new" "$D/fstab"
    [ "$(cat "$D/fstab")" = "new" ]
    [ "$(ls -A "$D" | wc -l)" = "2" ]
}

@test "replace_file_atomically gives the new file the mode of the one it replaces" {
    printf 'old\n' > "$D/loader.conf"
    chmod 0640 "$D/loader.conf"
    printf 'new\n' > "$D/new"
    chmod 0600 "$D/new"
    replace_file_atomically "$D/new" "$D/loader.conf"
    [ "$(stat -c %a "$D/loader.conf")" = "640" ]
}

@test "replace_file_atomically creates the destination when there is none" {
    printf 'new\n' > "$D/new"
    replace_file_atomically "$D/new" "$D/created"
    [ "$(cat "$D/created")" = "new" ]
}

@test "replace_file_atomically leaves the destination alone when the source can't be read" {
    printf 'old\n' > "$D/fstab"
    run replace_file_atomically "$D/missing" "$D/fstab"
    [ "$status" -eq 1 ]
    [ "$(cat "$D/fstab")" = "old" ]
    [ "$(ls -A "$D" | wc -l)" = "1" ]
}

@test "replace_file_atomically fails when the destination directory doesn't exist" {
    printf 'new\n' > "$D/new"
    run replace_file_atomically "$D/new" "$D/none/fstab"
    [ "$status" -eq 1 ]
}

@test "replace_file_atomically doesn't follow a symlink the destination name points through" {
    printf 'target\n' > "$D/real"
    ln -s real "$D/link"
    printf 'new\n' > "$D/new"
    replace_file_atomically "$D/new" "$D/link"
    [ ! -L "$D/link" ]
    [ "$(cat "$D/real")" = "target" ]
    [ "$(cat "$D/link")" = "new" ]
}

@test "replace_file_atomically refuses a planted name for its temporary file" {
    printf 'old\n' > "$D/fstab"
    printf 'new\n' > "$D/new"
    # The temporary name carries the PID and $RANDOM; a fixed RANDOM makes it known.
    RANDOM=1
    local planted
    planted="$D/fstab.lamboot-new.$$.$RANDOM"
    RANDOM=1
    ln -s "$D/victim" "$planted"
    local rc=0
    replace_file_atomically "$D/new" "$D/fstab" || rc=$?
    [ "$rc" -eq 1 ]
    [ ! -e "$D/victim" ]
    [ "$(cat "$D/fstab")" = "old" ]
}

# ── is_pe32plus ───────────────────────────────────────────────────────────

@test "is_pe32plus accepts a PE32+ image" {
    make_pe "$D/ok.efi"
    is_pe32plus "$D/ok.efi"
}

@test "is_pe32plus refuses PE32 (a 32-bit image)" {
    make_pe "$D/pe32.efi" 0b01
    run is_pe32plus "$D/pe32.efi"
    [ "$status" -eq 1 ]
}

@test "is_pe32plus refuses a file with no MZ, no PE signature, and a wild header offset" {
    printf 'not a pe' > "$D/text"
    run is_pe32plus "$D/text"
    [ "$status" -eq 1 ]
    make_pe "$D/nope.efi"
    printf 'QQ\0\0' | dd of="$D/nope.efi" bs=1 seek=128 conv=notrunc status=none
    run is_pe32plus "$D/nope.efi"
    [ "$status" -eq 1 ]
    make_pe "$D/wild.efi" 0b02 2000000
    run is_pe32plus "$D/wild.efi"
    [ "$status" -eq 1 ]
}

@test "is_pe32plus refuses an empty file, a short file, a missing file and a directory" {
    : > "$D/empty"
    printf 'MZ' > "$D/short"
    local f
    for f in "$D/empty" "$D/short" "$D/none" "$D"; do
        run is_pe32plus "$f"
        [ "$status" -eq 1 ] || { echo "accepted $f" >&2; return 1; }
    done
}

@test "is_pe32plus doesn't need the file command" {
    make_pe "$D/ok.efi"
    lbt_stub file 'exit 127'
    is_pe32plus "$D/ok.efi"
}
