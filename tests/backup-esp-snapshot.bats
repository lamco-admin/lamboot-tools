#!/usr/bin/env bats
# lib/lamboot-esp-snapshot.sh: snapshot an ESP tree, verify it, corrupt the ESP,
# restore it, compare byte for byte; an encrypted snapshot; the raw image. The
# "ESP" is a plain directory and the "partition" a plain file, so nothing here
# needs root, a mount or a loop device.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    ESP="$BATS_TEST_TMPDIR/esp"
    DEST="$BATS_TEST_TMPDIR/snap"
    mkdir -p "$ESP/EFI/BOOT" "$ESP/EFI/LamBoot/modules" "$ESP/EFI/empty"
    head -c 300000 /dev/zero | tr '\0' 'S' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    head -c 700000 /dev/zero | tr '\0' 'L' > "$ESP/EFI/LamBoot/lambootx64.efi"
    printf 'timeout = 3\n' > "$ESP/EFI/LamBoot/policy.toml"
    printf 'm1\n' > "$ESP/EFI/LamBoot/modules/m1.efi"
    printf 'hidden\n' > "$ESP/EFI/LamBoot/.install-manifest"
    chmod 0700 "$ESP/EFI/LamBoot/policy.toml"
    chmod 0644 "$ESP/EFI/BOOT/BOOTX64.EFI"
    chmod 0755 "$ESP/EFI/empty"
    export LAMBOOT_AGE_BIN=/nonexistent/age LAMBOOT_GPG_BIN=/nonexistent/gpg
}

call() { run --separate-stderr bash "$BK_HARNESS/esp-call.sh" "$@" < /dev/null; }
tree_sums() { ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ); }
result() { printf '%s\n' "$output" | grep '^RESULT '; }

make_stubs() {
    cat > "$BATS_TEST_TMPDIR/stubs/age" <<'AGE'
#!/bin/bash
# A reversible stand-in for age: base64 of the file.
mode=enc; out=""; in=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --decrypt|-d) mode=dec ;;
        --recipient|-r|--identity|-i) shift ;;
        --output|-o) out="$2"; shift ;;
        --) in="$2"; shift ;;
    esac
    shift
done
printf 'age %s\n' "$mode" >> "${STUB_LOG:-/dev/null}"
if [[ $mode == enc ]]; then base64 "$in" > "$out"; else base64 -d "$in" > "$out"; fi
AGE
    chmod +x "$BATS_TEST_TMPDIR/stubs/age"
    export LAMBOOT_AGE_BIN="$BATS_TEST_TMPDIR/stubs/age"
}

# ── save ─────────────────────────────────────────────────────────────────

@test "esp_snapshot_save makes a 0700 directory with the manifest, the archive, the info and the sums" {
    call esp_snapshot_save "$ESP" "$DEST"
    [ "$status" -eq 0 ]
    [ "$(stat -c %a "$DEST")" = "700" ]
    for f in esp-manifest.tsv esp-tree.tar.gz esp-snapshot.json SHA256SUMS; do [ -f "$DEST/$f" ] || { echo "missing $f" >&2; return 1; }; done
    [[ "$(result)" == "RESULT files=5 bytes=1000022 "* ]]
}

@test "the manifest lists every file with its path, size, mode and SHA-256" {
    call esp_snapshot_save "$ESP" "$DEST"
    local want got
    want=$(sha256sum "$ESP/EFI/LamBoot/policy.toml" | cut -d' ' -f1)
    grep -qP "^F\t700\t12\t$want\tEFI/LamBoot/policy.toml$" "$DEST/esp-manifest.tsv"
    grep -qP "^F\t644\t300000\t[0-9a-f]{64}\tEFI/BOOT/BOOTX64.EFI$" "$DEST/esp-manifest.tsv"
    grep -qP "^D\t755\t0\t-\tEFI/empty$" "$DEST/esp-manifest.tsv"
    grep -qP "\tEFI/LamBoot/.install-manifest$" "$DEST/esp-manifest.tsv"
    [ "$(head -n 1 "$DEST/esp-manifest.tsv")" = "# lamboot-esp-snapshot 1" ]
}

@test "esp_snapshot_save refuses a DEST that isn't empty (4), and an ESP entry that isn't a file or directory (4)" {
    mkdir "$DEST"; : > "$DEST/x"
    call esp_snapshot_save "$ESP" "$DEST"
    [ "$status" -eq 4 ]
    rm -rf "$DEST"
    ln -s /etc/hostname "$ESP/EFI/link"
    call esp_snapshot_save "$ESP" "$DEST"
    [ "$status" -eq 4 ]
    [ ! -e "$DEST" ]
}

@test "esp_snapshot_save refuses a path with a tab or a newline" {
    : > "$ESP/EFI/bad"$'\t'"name"
    call esp_snapshot_save "$ESP" "$DEST"
    [ "$status" -eq 4 ]
    [ ! -e "$DEST" ]
}

@test "esp_snapshot_save leaves nothing behind when a file can't be read" {
    chmod 000 "$ESP/EFI/LamBoot/policy.toml"
    call esp_snapshot_save "$ESP" "$DEST"
    chmod 700 "$ESP/EFI/LamBoot/policy.toml"
    [ "$status" -eq 1 ]
    [ ! -e "$DEST" ]
}

@test "esp_snapshot_save refuses / and a missing ESP" {
    call esp_snapshot_save / "$DEST"
    [ "$status" -ne 0 ]
    call esp_snapshot_save "$BATS_TEST_TMPDIR/nope" "$DEST"
    [ "$status" -eq 1 ]
}

# ── verify ───────────────────────────────────────────────────────────────

@test "esp_snapshot_verify passes a fresh snapshot" {
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 0 ]
    [[ "$(result)" == "RESULT files=5 "* ]]
}

@test "a flipped byte in the archive fails verify (2), whichever byte" {
    call esp_snapshot_save "$ESP" "$DEST"
    local size i
    size=$(stat -c %s "$DEST/esp-tree.tar.gz")
    for i in 20 $((size / 2)) $((size - 5)); do
        cp -a "$DEST" "$BATS_TEST_TMPDIR/copy"
        lbt_flip_byte "$BATS_TEST_TMPDIR/copy/esp-tree.tar.gz" "$i"
        call esp_snapshot_verify "$BATS_TEST_TMPDIR/copy"
        [ "$status" -eq 2 ] || { echo "byte $i: verify exited $status" >&2; return 1; }
        rm -rf "$BATS_TEST_TMPDIR/copy"
    done
}

@test "a changed manifest fails verify" {
    call esp_snapshot_save "$ESP" "$DEST"
    printf 'F\t644\t1\t%s\tEFI/extra\n' "$(printf '0%.0s' {1..64})" >> "$DEST/esp-manifest.tsv"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 2 ]
}

@test "without SHA256SUMS, the archive is still compared with the manifest, file by file" {
    call esp_snapshot_save "$ESP" "$DEST"
    mkdir "$BATS_TEST_TMPDIR/x"
    tar -xzf "$DEST/esp-tree.tar.gz" -C "$BATS_TEST_TMPDIR/x"
    printf 'tampered' > "$BATS_TEST_TMPDIR/x/EFI/LamBoot/policy.toml"
    ( cd "$BATS_TEST_TMPDIR/x" && tar -czf "$DEST/esp-tree.tar.gz" EFI )
    rm "$DEST/SHA256SUMS"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 2 ]
}

@test "an archive with a symlink or an outside path is refused, not extracted" {
    call esp_snapshot_save "$ESP" "$DEST"
    mkdir "$BATS_TEST_TMPDIR/x"
    ln -s /etc "$BATS_TEST_TMPDIR/x/EFI"
    ( cd "$BATS_TEST_TMPDIR/x" && tar -czf "$DEST/esp-tree.tar.gz" EFI )
    rm "$DEST/SHA256SUMS"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 1 ]
}

@test "esp_snapshot_verify on something that isn't a snapshot is 1" {
    mkdir "$BATS_TEST_TMPDIR/empty"
    call esp_snapshot_verify "$BATS_TEST_TMPDIR/empty"
    [ "$status" -eq 1 ]
}

# ── restore ──────────────────────────────────────────────────────────────

damage_esp() {
    printf 'corrupt' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    rm "$ESP/EFI/LamBoot/lambootx64.efi"
    rm -r "$ESP/EFI/LamBoot/modules"
    chmod 0600 "$ESP/EFI/LamBoot/policy.toml"
    printf 'new\n' > "$ESP/EFI/LamBoot/extra.efi"
}

@test "snapshot, corrupt, restore: every file of the snapshot is back byte for byte" {
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 0 ]
    grep -v 'extra.efi' <( tree_sums "$ESP" ) | diff - "$BATS_TEST_TMPDIR/before"
}

@test "restore reports what changed: the files written, the count that matched, the extras it left" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    local r
    r=$(result)
    [[ "$r" == *"unchanged=1 "* ]]
    [[ "$r" == *"EFI/BOOT/BOOTX64.EFI"* && "$r" == *"EFI/LamBoot/lambootx64.efi"* && "$r" == *"EFI/LamBoot/modules/m1.efi"* ]]
    [[ "$r" == *"extra=[EFI/LamBoot/extra.efi]"* ]]
    [ -f "$ESP/EFI/LamBoot/extra.efi" ]
}

@test "restore --prune removes the files the snapshot doesn't have" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP" --prune
    [ "$status" -eq 0 ]
    [ ! -e "$ESP/EFI/LamBoot/extra.efi" ]
}

@test "restore puts the modes back" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$(stat -c %a "$ESP/EFI/LamBoot/policy.toml")" = "700" ]
    [ "$(stat -c %a "$ESP/EFI/BOOT/BOOTX64.EFI")" = "644" ]
}

@test "restore leaves no temporary file next to its targets" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    [ -z "$(find "$ESP" -name '*.lamboot-restore.*')" ]
}

@test "restore is refused (1) and writes nothing when the snapshot doesn't verify" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    lbt_flip_byte "$DEST/esp-tree.tar.gz" 40
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 1 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
}

@test "restore is refused (4) before the first write when a path has the wrong type" {
    call esp_snapshot_save "$ESP" "$DEST"
    rm -r "$ESP/EFI/LamBoot/modules"; printf 'a file\n' > "$ESP/EFI/LamBoot/modules"
    printf 'corrupt' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 4 ]
    [ "$(cat "$ESP/EFI/BOOT/BOOTX64.EFI")" = "corrupt" ]
}

@test "restore refuses / and a missing ESP" {
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_restore "$DEST" /
    [ "$status" -ne 0 ]
    call esp_snapshot_restore "$DEST" "$BATS_TEST_TMPDIR/nope"
    [ "$status" -eq 1 ]
}

@test "restore onto an empty ESP rebuilds the whole tree, empty directory included" {
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    call esp_snapshot_save "$ESP" "$DEST"
    rm -rf "$ESP"; mkdir "$ESP"
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
    [ -d "$ESP/EFI/empty" ]
}

# ── encryption (B7) ──────────────────────────────────────────────────────

@test "--encrypt-to with neither age nor gpg is refused clearly (7) and leaves no directory" {
    call esp_snapshot_save "$ESP" "$DEST" --encrypt-to age1abcdef
    [ "$status" -eq 7 ]
    [[ "$stderr$output" == *"neither is installed"* ]]
    [ ! -e "$DEST" ]
}

@test "--encrypt-to age leaves only the encrypted archive, never the plain one" {
    make_stubs
    call esp_snapshot_save "$ESP" "$DEST" --encrypt-to age1abcdef
    [ "$status" -eq 0 ]
    [ -f "$DEST/esp-tree.tar.gz.age" ]
    [ ! -e "$DEST/esp-tree.tar.gz" ]
    ! grep -q 'LLLLLLLL' "$DEST/esp-tree.tar.gz.age"
    grep -q '"encrypted":"age"' "$DEST/esp-snapshot.json"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 0 ]
}

@test "an encrypted snapshot restores with the identity, and a flipped byte still fails verify" {
    make_stubs
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    call esp_snapshot_save "$ESP" "$DEST" --encrypt-to age:age1abcdef
    damage_esp
    printf 'identity\n' > "$BATS_TEST_TMPDIR/id.txt"
    ESP_SNAPSHOT_IDENTITY="$BATS_TEST_TMPDIR/id.txt" call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 0 ]
    grep -v 'extra.efi' <( tree_sums "$ESP" ) | diff - "$BATS_TEST_TMPDIR/before"
    lbt_flip_byte "$DEST/esp-tree.tar.gz.age" 30
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 2 ]
}

@test "restoring an age snapshot without an identity is refused (4), nothing written" {
    make_stubs
    call esp_snapshot_save "$ESP" "$DEST" --encrypt-to age1abcdef
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 4 ]
    [ "$(cat "$ESP/EFI/BOOT/BOOTX64.EFI")" = "corrupt" ]
}

@test "a bad --encrypt-to recipient that looks like an option is refused" {
    make_stubs
    call esp_snapshot_save "$ESP" "$DEST" --encrypt-to age:--output
    [ "$status" -eq 1 ]
    [ ! -e "$DEST" ]
}

# ── the raw image ────────────────────────────────────────────────────────

make_part() {
    head -c 2097152 /dev/zero | tr '\0' 'P' > "$1"
    printf 'boot-sector-marker' | dd of="$1" bs=1 seek=510 conv=notrunc 2>/dev/null
}

@test "image save, verify, then a flipped byte fails verify (2)" {
    make_part "$BATS_TEST_TMPDIR/part.img"
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_image_save "$BATS_TEST_TMPDIR/part.img" "$DEST"
    [ "$status" -eq 0 ]
    call esp_snapshot_image_verify "$DEST"
    [ "$status" -eq 0 ]
    grep -q 'esp-image.img.gz' "$DEST/SHA256SUMS"
    call esp_snapshot_verify "$DEST"
    [ "$status" -eq 0 ]
    cp -a "$DEST" "$BATS_TEST_TMPDIR/copy"
    lbt_flip_byte "$BATS_TEST_TMPDIR/copy/esp-image.img.gz" 30
    call esp_snapshot_image_verify "$BATS_TEST_TMPDIR/copy"
    [ "$status" -eq 2 ]
}

@test "image restore writes the saved bytes back and reads them back" {
    make_part "$BATS_TEST_TMPDIR/part.img"
    cp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_image_save "$BATS_TEST_TMPDIR/part.img" "$DEST"
    head -c 2097152 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/part.img"
    call esp_snapshot_image_restore "$DEST" "$BATS_TEST_TMPDIR/part.img"
    [ "$status" -eq 0 ]
    cmp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
}

@test "image restore onto a differently sized target is refused (4) and writes nothing" {
    make_part "$BATS_TEST_TMPDIR/part.img"
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_image_save "$BATS_TEST_TMPDIR/part.img" "$DEST"
    head -c 1048576 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/small.img"
    cp "$BATS_TEST_TMPDIR/small.img" "$BATS_TEST_TMPDIR/small.orig"
    call esp_snapshot_image_restore "$DEST" "$BATS_TEST_TMPDIR/small.img"
    [ "$status" -eq 4 ]
    cmp "$BATS_TEST_TMPDIR/small.img" "$BATS_TEST_TMPDIR/small.orig"
}

@test "image restore refuses a target whose PARTUUID isn't the saved one unless --force" {
    make_part "$BATS_TEST_TMPDIR/part.img"
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_image_save "$BATS_TEST_TMPDIR/part.img" "$DEST"
    sed -i 's/"partuuid":""/"partuuid":"d6c9cd10-8cc7-4904-a071-ad94798cb9ad"/' "$DEST/esp-image.json"
    ( cd "$DEST" && grep -v ' esp-image\.json' SHA256SUMS > S.new && sha256sum esp-image.json >> S.new && mv S.new SHA256SUMS )
    head -c 2097152 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/target.img"
    call esp_snapshot_image_restore "$DEST" "$BATS_TEST_TMPDIR/target.img"
    [ "$status" -eq 4 ]
    [[ "$stderr$output" == *"--force"* ]]
    call esp_snapshot_image_restore "$DEST" "$BATS_TEST_TMPDIR/target.img" --force
    [ "$status" -eq 0 ]
    cmp "$BATS_TEST_TMPDIR/target.img" "$BATS_TEST_TMPDIR/part.img"
}

# ── the plan (--dry-run) ─────────────────────────────────────────────────

@test "esp_snapshot_restore --dry-run fills the results and writes nothing" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    call esp_snapshot_restore "$DEST" "$ESP" --dry-run --prune
    [ "$status" -eq 0 ]
    local r
    r=$(result)
    [[ "$r" == *"EFI/BOOT/BOOTX64.EFI"* && "$r" == *"extra=[EFI/LamBoot/extra.efi]"* ]]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
    [ -f "$ESP/EFI/LamBoot/extra.efi" ]
}

@test "esp_snapshot_restore rejects an argument it doesn't know" {
    call esp_snapshot_save "$ESP" "$DEST"
    call esp_snapshot_restore "$DEST" "$ESP" --wipe
    [ "$status" -eq 1 ]
}

# ── room ─────────────────────────────────────────────────────────────────
# An ESP with kernels on it is larger than /run. A file size limit stands for a
# place that can't hold the files: whatever unpacks them fails.

limited() { run --separate-stderr bash -c 'ulimit -f 200; exec bash "$@"' _ "$BK_HARNESS/esp-call.sh" "$@" < /dev/null; }

@test "saving and verifying need no room to unpack the ESP" {
    limited esp_snapshot_save "$ESP" "$DEST"
    [ "$status" -eq 0 ]
    limited esp_snapshot_verify "$DEST"
    [ "$status" -eq 0 ]
    [[ "$(result)" == "RESULT files=5 bytes=1000022 "* ]]
}

# repack CHANGE: the archive unpacked, changed by CHANGE and packed again, with
# no SHA256SUMS to answer for it.
repack() {
    local x="$BATS_TEST_TMPDIR/x"
    rm -rf "$x"; mkdir "$x"
    tar -xzf "$DEST/esp-tree.tar.gz" -C "$x"
    ( cd "$x" && eval "$1" )
    tar -czf "$DEST/esp-tree.tar.gz" -C "$x" EFI
    rm -f "$DEST/SHA256SUMS"
}

@test "a missing file, an extra file, a missing empty directory and a truncated archive each fail verify" {
    call esp_snapshot_save "$ESP" "$DEST"
    cp -a "$DEST" "$BATS_TEST_TMPDIR/good"
    local change
    for change in 'rm EFI/LamBoot/modules/m1.efi' 'echo x > EFI/LamBoot/extra' 'rmdir EFI/empty' 'mkdir EFI/more'; do
        rm -rf "$DEST"; cp -a "$BATS_TEST_TMPDIR/good" "$DEST"
        repack "$change"
        call esp_snapshot_verify "$DEST"
        [ "$status" -eq 2 ] || { echo "$change: verify exited $status" >&2; return 1; }
    done
    rm -rf "$DEST"; cp -a "$BATS_TEST_TMPDIR/good" "$DEST"
    truncate -s -200 "$DEST/esp-tree.tar.gz"; rm "$DEST/SHA256SUMS"
    call esp_snapshot_verify "$DEST"
    [ "$status" -ne 0 ]
}

@test "a restore without room to unpack says how much it needs and writes nothing" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    printf '#!/bin/sh\necho "Filesystem 1-blocks Used Available Capacity Mounted"\necho "x 100 90 10 90%% /"\n' > "$BATS_TEST_TMPDIR/stubs/df"
    chmod +x "$BATS_TEST_TMPDIR/stubs/df"
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"no room to unpack"*"needs 2 MiB"* ]]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
    call esp_snapshot_restore "$DEST" "$ESP" --dry-run
    [ "$status" -eq 0 ]
}

@test "a restore unpacks beside the snapshot and leaves nothing there" {
    call esp_snapshot_save "$ESP" "$DEST"
    damage_esp
    call esp_snapshot_restore "$DEST" "$ESP"
    [ "$status" -eq 0 ]
    [ -z "$(find "$DEST" -name '.lamboot-restore.*')" ]
}
