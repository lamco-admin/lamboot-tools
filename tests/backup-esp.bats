#!/usr/bin/env bats
# lamboot-backup --include-esp, --esp-only, --include-disk, --encrypt-to: the
# ESP snapshot through the tool. The ESP is a directory (--esp), the partition a
# plain file (--esp-device); no root, no mount, no device.

load fixtures/small/backup-harness/helpers

setup() {
    backup_setup
    backup_require_jq
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    ESP="$BATS_TEST_TMPDIR/esp"
    mkdir -p "$ESP/EFI/BOOT" "$ESP/EFI/LamBoot"
    head -c 200000 /dev/zero | tr '\0' 'S' > "$ESP/EFI/BOOT/BOOTX64.EFI"
    head -c 300000 /dev/zero | tr '\0' 'L' > "$ESP/EFI/LamBoot/lambootx64.efi"
    printf 'timeout = 3\n' > "$ESP/EFI/LamBoot/policy.toml"
    export LAMBOOT_AGE_BIN=/nonexistent/age LAMBOOT_GPG_BIN=/nonexistent/gpg
}

tree_sums() { ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ); }
esp_dirs() { ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-* 2>/dev/null; }
damage() { printf 'corrupt' > "$ESP/EFI/BOOT/BOOTX64.EFI"; rm "$ESP/EFI/LamBoot/lambootx64.efi"; }
make_age_stub() {
    cat > "$BATS_TEST_TMPDIR/stubs/age" <<'AGE'
#!/bin/bash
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
if [[ $mode == enc ]]; then base64 "$in" > "$out"; else base64 -d "$in" > "$out"; fi
AGE
    chmod +x "$BATS_TEST_TMPDIR/stubs/age"
    export LAMBOOT_AGE_BIN="$BATS_TEST_TMPDIR/stubs/age"
}

@test "save --include-esp makes a backup directory with the ESP files, the NVRAM snapshot and the info" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    [ "$status" -eq 0 ]
    local d
    d=$(esp_dirs)
    [ -f "$d/SUCCESS.flag" ]
    [ -f "$d/esp/esp-manifest.tsv" ]
    [ -f "$d/nvram-snapshot.json" ]
    [ "$(jq -r .kind "$d/SNAPSHOT-INFO.json")" = "esp" ]
    [ "$(jq -r .label "$d/SNAPSHOT-INFO.json")" = "pre-repair" ]
    [ -f "$LAMBOOT_BACKUP_ROOT/lamboot/pre-repair.json" ]
    [ "$(stat -c %a "$d")" = "700" ]
}

@test "the envelope's backup_dir names the directory, and verify and list agree it is intact" {
    backup_run save pre-repair --include-esp --esp "$ESP" --json
    local d
    d=$(esp_dirs)
    [ "$(printf '%s' "$output" | jq -r .backup_dir)" = "$d" ]
    backup_run verify pre-repair-no-such
    backup_run verify "$(basename "$d" | sed 's/^lamboot-backup-//')"
    [ "$status" -eq 0 ]
    backup_run list
    [[ "$output" == *"esp"*"ok"* ]]
}

@test "snapshot, corrupt the ESP, restore --include-esp: files and boot order back, current ESP saved first" {
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    backup_run save pre-repair --include-esp --esp "$ESP"
    damage
    printf '0003,0004,0000,0001\n' > "$STUB_NVRAM/order"
    backup_run_typed restore restore pre-repair --include-esp --esp "$ESP"
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
    [ "$(backup_nvram_order)" = "0004,0003,0002,0000,0001" ]
    local pre
    pre=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-backup-*/esp-pre-restore)
    [ -f "$pre/esp-manifest.tsv" ]
}

@test "restore --include-esp --dry-run lists what it would write and changes nothing" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    damage
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    backup_run restore pre-repair --include-esp --esp "$ESP" --dry-run
    [[ "$output$stderr" == *"EFI/BOOT/BOOTX64.EFI"* ]]
    [[ "$output$stderr" == *"2 file(s) would be written"* ]]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
    [ "$(backup_nvram_order)" = "0004,0003,0002,0000,0001" ]
}

@test "restore without the typed word exits 5 and writes neither the ESP nor the NVRAM" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    damage
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    backup_run restore pre-repair --include-esp --esp "$ESP"
    [ "$status" -eq 5 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
}

@test "a corrupt ESP snapshot is refused by restore with the ESP untouched, and verify says 2" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    local d
    d=$(esp_dirs)
    lbt_flip_byte "$d/esp/esp-tree.tar.gz" 40
    damage
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    backup_run_typed restore restore pre-repair --include-esp --esp "$ESP"
    [ "$status" -ne 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
    backup_run verify "${d##*/lamboot-backup-}"
    [ "$status" -eq 2 ]
}

@test "restore --include-esp --yes restores the ESP and the NVRAM with stdin closed" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    damage
    backup_run_closed restore pre-repair --include-esp --esp "$ESP" --yes
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
}

@test "restore --esp-only --yes restores the ESP files with stdin closed" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    damage
    backup_run_closed restore esp-copy --esp-only --esp "$ESP" --yes
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
}

@test "restore --include-esp --force answers the confirmation, as restore --force always did" {
    backup_run save pre-repair --include-esp --esp "$ESP"
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    damage
    backup_run_closed restore pre-repair --include-esp --esp "$ESP" --force
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
}

@test "restore --esp-only --force answers the confirmation" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    damage
    backup_run_closed restore esp-copy --esp-only --esp "$ESP" --force
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
}

@test "--esp-only saves and restores the ESP alone and needs no UEFI" {
    export BK_FIRMWARE=bios
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    backup_run save esp-copy --esp-only --esp "$ESP"
    [ "$status" -eq 0 ]
    local d
    d=$(esp_dirs)
    [ ! -e "$d/nvram-snapshot.json" ]
    damage
    backup_run_typed restore restore esp-copy --esp-only --esp "$ESP"
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
    ! grep -q '^efibootmgr' "$STUB_LOG"
}

@test "a second ESP backup with the same label exits 4" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    backup_run save esp-copy --esp-only --esp "$ESP"
    [ "$status" -eq 4 ]
    [ "$(esp_dirs | wc -l)" -eq 1 ]
}

@test "save --include-esp --dry-run creates nothing" {
    backup_run save pre-repair --include-esp --esp "$ESP" --dry-run
    [ "$status" -eq 0 ]
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "restore --prune removes files the snapshot doesn't have; by default they stay" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    printf 'new\n' > "$ESP/EFI/LamBoot/extra.efi"
    backup_run_typed restore restore esp-copy --esp-only --esp "$ESP"
    [ -f "$ESP/EFI/LamBoot/extra.efi" ]
    backup_run_typed restore restore esp-copy --esp-only --esp "$ESP" --prune
    [ ! -e "$ESP/EFI/LamBoot/extra.efi" ]
}

@test "delete removes an ESP backup directory" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    backup_run save other --esp-only --esp "$ESP"
    # the older one isn't the newest successful backup, so it can go
    local old
    old=$(esp_dirs | head -1)
    backup_run_typed delete delete "${old##*/lamboot-backup-}"
    [ "$status" -eq 0 ]
    [ ! -d "$old" ]
}

@test "show of an ESP backup directory says what it holds" {
    backup_run save esp-copy --esp-only --esp "$ESP"
    backup_run show esp-copy
    [ "$status" -eq 0 ]
    [[ "$output" == *"ESP:       3 file(s)"* ]]
    [[ "$output" == *"Label:     esp-copy"* ]]
}

# ── encryption (B7) ──────────────────────────────────────────────────────

@test "--encrypt-to with neither age nor gpg exits 7 and leaves no backup directory" {
    backup_run save esp-copy --esp-only --esp "$ESP" --encrypt-to age1abcdef
    [ "$status" -eq 7 ]
    [[ "$output$stderr" == *"neither is installed"* ]]
    [ -z "$(esp_dirs)" ]
}

@test "--encrypt-to without an ESP flag is a usage error" {
    backup_run save pre-migration --encrypt-to age1abcdef
    [ "$status" -eq 1 ]
}

@test "an encrypted ESP backup holds no plain archive and restores with --identity" {
    make_age_stub
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    backup_run save esp-copy --esp-only --esp "$ESP" --encrypt-to age:age1abcdef
    [ "$status" -eq 0 ]
    local d
    d=$(esp_dirs)
    [ -f "$d/esp/esp-tree.tar.gz.age" ]
    [ ! -e "$d/esp/esp-tree.tar.gz" ]
    backup_run verify "${d##*/lamboot-backup-}"
    [ "$status" -eq 0 ]
    damage
    printf 'id\n' > "$BATS_TEST_TMPDIR/id.txt"
    backup_run_typed restore restore esp-copy --esp-only --esp "$ESP"
    [ "$status" -eq 4 ]
    backup_run_typed restore restore esp-copy --esp-only --esp "$ESP" --identity "$BATS_TEST_TMPDIR/id.txt"
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
}

# ── the raw image ────────────────────────────────────────────────────────

@test "--include-disk saves the raw partition image and --include-disk restore writes it back" {
    head -c 1048576 /dev/zero | tr '\0' 'P' > "$BATS_TEST_TMPDIR/part.img"
    cp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
    backup_run save esp-copy --esp-only --include-disk --esp "$ESP" --esp-device "$BATS_TEST_TMPDIR/part.img"
    [ "$status" -eq 0 ]
    local d
    d=$(esp_dirs)
    [ -f "$d/esp/esp-image.img.gz" ]
    head -c 1048576 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/part.img"
    backup_run_typed overwrite restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/part.img"
    [ "$status" -eq 0 ]
    cmp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
}

@test "the raw image restore takes --yes too" {
    head -c 1048576 /dev/zero | tr '\0' 'P' > "$BATS_TEST_TMPDIR/part.img"
    cp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
    backup_run save esp-copy --esp-only --include-disk --esp "$ESP" --esp-device "$BATS_TEST_TMPDIR/part.img"
    head -c 1048576 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/part.img"
    backup_run_closed restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/part.img" --yes
    [ "$status" -eq 0 ]
    cmp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/orig.img"
}

@test "--force doesn't answer the raw image prompt: there it only overrides a PARTUUID mismatch" {
    head -c 1048576 /dev/zero | tr '\0' 'P' > "$BATS_TEST_TMPDIR/part.img"
    backup_run save esp-copy --esp-only --include-disk --esp "$ESP" --esp-device "$BATS_TEST_TMPDIR/part.img"
    head -c 1048576 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/part.img"
    cp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/dmg.img"
    backup_run_closed restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/part.img" --force
    [ "$status" -eq 5 ]
    cmp "$BATS_TEST_TMPDIR/part.img" "$BATS_TEST_TMPDIR/dmg.img"
}

@test "a raw restore onto a differently sized target exits 4 and writes nothing" {
    head -c 1048576 /dev/zero | tr '\0' 'P' > "$BATS_TEST_TMPDIR/part.img"
    backup_run save esp-copy --esp-only --include-disk --esp "$ESP" --esp-device "$BATS_TEST_TMPDIR/part.img"
    head -c 524288 /dev/zero | tr '\0' 'X' > "$BATS_TEST_TMPDIR/small.img"
    cp "$BATS_TEST_TMPDIR/small.img" "$BATS_TEST_TMPDIR/small.orig"
    backup_run_typed overwrite restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/small.img"
    [ "$status" -eq 4 ]
    cmp "$BATS_TEST_TMPDIR/small.img" "$BATS_TEST_TMPDIR/small.orig"
}

# ── --offline ────────────────────────────────────────────────────────────

# offline_stubs: a disk image whose attach and mounts are stubs. The mount stub
# copies the ESP directory the test owns into the mount point and, for a
# read-write mount, the umount stub copies it back, so the tool reads and writes
# a real tree. Every host command logs its arguments.
offline_stubs() {
    export HOST_LOG="$BATS_TEST_TMPDIR/host.log" FAKE_ESP="$ESP" BK_FAKE_LOOP=/dev/loop99
    : > "$HOST_LOG"
    DISK="$BATS_TEST_TMPDIR/disk.img"; : > "$DISK"
    local stubs="$BATS_TEST_TMPDIR/stubs"
    printf '#!/bin/bash\necho "losetup $*" >> "$HOST_LOG"; case "$*" in *--detach*) ;; *) echo /dev/loop99 ;; esac\n' > "$stubs/losetup"
    printf '#!/bin/bash\necho "partprobe $*" >> "$HOST_LOG"\n' > "$stubs/partprobe"
    printf '#!/bin/bash\nexit 0\n' > "$stubs/sleep"
    printf '#!/bin/bash\necho "sync $*" >> "$HOST_LOG"\n' > "$stubs/sync"
    printf '#!/bin/bash\necho "DOS/MBR boot sector"\n' > "$stubs/file"
    printf '#!/bin/bash\nprintf "%%s\\n" "/dev/loop99 " "/dev/loop99p1 vfat"\n' > "$stubs/lsblk"
    printf '#!/bin/bash\necho "mount $*" >> "$HOST_LOG"; mp="${@: -1}"; cp -a "$FAKE_ESP"/. "$mp"/; case "$*" in *"-o rw"*) echo "$mp" >> "$HOST_LOG.rw" ;; esac\n' > "$stubs/mount"
    printf '#!/bin/bash\necho "umount $*" >> "$HOST_LOG"; mp="${@: -1}"; if grep -qxF "$mp" "$HOST_LOG.rw" 2>/dev/null; then cp -a "$mp"/. "$FAKE_ESP"/; fi\n' > "$stubs/umount"
    chmod +x "$stubs"/{losetup,partprobe,sleep,sync,file,lsblk,mount,umount}
}

@test "restore --esp-only --offline DISK writes the ESP of the disk, attached with a read-write ESP (rw-esp)" {
    offline_stubs
    backup_run save esp-copy --esp-only --esp "$ESP"
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/before"
    damage
    backup_run_closed restore esp-copy --esp-only --offline "$DISK" --yes
    [ "$status" -eq 0 ]
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/before"
    grep -q '^losetup --find --show --partscan' "$HOST_LOG"
    ! grep -q -- '--read-only' "$HOST_LOG"
    grep -q 'mount -o rw /dev/loop99p1' "$HOST_LOG"
    grep -q '^sync' "$HOST_LOG"
}

@test "restore --esp-only --offline DISK --dry-run reads the disk read-only, lists the writes and writes nothing" {
    offline_stubs
    backup_run save esp-copy --esp-only --esp "$ESP"
    damage
    tree_sums "$ESP" > "$BATS_TEST_TMPDIR/dmg"
    backup_run_closed restore esp-copy --esp-only --offline "$DISK" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output$stderr" == *"would be written"* ]]
    grep -q 'losetup --find --show --read-only' "$HOST_LOG"
    grep -q 'mount -o ro /dev/loop99p1' "$HOST_LOG"
    tree_sums "$ESP" | diff - "$BATS_TEST_TMPDIR/dmg"
}

@test "restore --offline DISK without --esp-only is a usage error: a VM's NVRAM is --vars-file" {
    offline_stubs
    backup_run_closed restore anything --offline "$DISK" --dry-run
    [ "$status" -eq 1 ]
    ! grep -q '^losetup' "$HOST_LOG"
}

@test "restore --esp-only --offline with a disk that isn't there exits 4 and attaches nothing" {
    offline_stubs
    backup_run_closed restore esp-copy --esp-only --offline "$BATS_TEST_TMPDIR/nope.img" --dry-run
    [ "$status" -eq 4 ]
    ! grep -q '^losetup' "$HOST_LOG"
}

@test "restore --include-disk --offline is refused with 6: the partition is mounted while the disk is attached" {
    offline_stubs
    backup_run_closed restore esp-copy --esp-only --include-disk --esp-device "$BATS_TEST_TMPDIR/p.img" --offline "$DISK" --dry-run
    [ "$status" -eq 6 ]
}

@test "save --esp-only --offline DISK --dry-run looks inside the disk read-only instead of ending with 3" {
    offline_stubs
    backup_run_closed save esp-copy --esp-only --offline "$DISK" --dry-run
    [ "$status" -eq 0 ]
    grep -q 'losetup --find --show --read-only' "$HOST_LOG"
    [ -z "$(ls -A "$LAMBOOT_BACKUP_ROOT")" ]
}

@test "save --esp-only --offline DISK saves the ESP of the disk, attached read-only" {
    offline_stubs
    backup_run_closed save esp-copy --esp-only --offline "$DISK"
    [ "$status" -eq 0 ]
    grep -q 'losetup --find --show --read-only' "$HOST_LOG"
    grep -q 'mount -o ro /dev/loop99p1' "$HOST_LOG"
    [ -f "$(esp_dirs)/esp/esp-manifest.tsv" ]
}

@test "save --offline DISK without --esp-only is a usage error, not a silent local save" {
    backup_run save pre-migration --offline /nonexistent --dry-run
    [ "$status" -eq 1 ]
}

@test "an ESP backup's directory is the run's one backup directory, named lamboot-backup-RUNID, and the envelope reports it" {
    backup_run_closed save esp-copy --esp-only --esp "$ESP" --json
    [ "$status" -eq 0 ]
    local d
    d=$(esp_dirs)
    [ "$(esp_dirs | wc -l)" -eq 1 ]
    [[ "$(basename "$d")" =~ ^lamboot-backup-[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9a-f]{6}$ ]]
    [ "$(printf '%s' "$output" | jq -r .backup_dir)" = "$d" ]
    jq -e '.tool == "backup"' "$d/MANIFEST.json" >/dev/null
}
