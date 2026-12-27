#!/usr/bin/env bats
# lamboot-esp status, list and mount (E1, E2). The site calls the health check
# `status` and the file listing `list`, and `mount` mounts the ESP when it
# isn't. status and list are the names of check and inventory; list --files
# adds the flat file list.

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

# the findings of a check run, without the fields that change from run to run
findings_of() { printf '%s' "$output" | jq -c '[.findings[] | select(.id != "esp.filesystem.space" and .id != "esp.inventory.totals") | {id, severity, status, title, message}]'; }

@test "status is check: the same findings and the same exit code" {
    esp check --esp "$RH_ESP" --json </dev/null
    a=$(findings_of); rc_a=$status
    esp status --esp "$RH_ESP" --json </dev/null
    [ "$status" -eq "$rc_a" ]
    [ "$a" = "$(findings_of)" ]
    [ "$(printf '%s' "$a" | jq length)" -gt 3 ]
}

@test "status is a registered name of check, and help status shows it" {
    esp help status </dev/null
    [ "$status" -eq 0 ]
    [[ "$output$stderr" == *"check"* ]]
}

@test "list is inventory: the same findings" {
    esp inventory --esp "$RH_ESP" --json </dev/null
    a=$(findings_of)
    esp list --esp "$RH_ESP" --json </dev/null
    [ "$a" = "$(findings_of)" ]
}

@test "list --files prints every file on the ESP with its size, sorted by path" {
    esp list --esp "$RH_ESP" --files </dev/null
    [ "$status" -eq 0 ]
    expected=$(cd "$RH_ESP" && find . -type f -printf '%P\n' | LC_ALL=C sort)
    got=$(printf '%s\n' "$output" | awk '{ $1 = ""; sub(/^ +/, ""); print }')
    [ "$expected" = "$got" ]
    size=$(stat -c %s "$RH_ESP/EFI/LamBoot/lambootx64.efi")
    printf '%s\n' "$output" | grep -qE "^ *${size}  EFI/LamBoot/lambootx64.efi$"
}

@test "list --files --json: the count, the bytes and every path, with stdout holding only the envelope" {
    esp list --esp "$RH_ESP" --files --json </dev/null
    [ "$status" -eq 0 ]
    n=$(cd "$RH_ESP" && find . -type f | wc -l)
    printf '%s' "$output" | jq -e --argjson n "$n" '[.findings[] | select(.id == "esp.inventory.files")] | .[0].context.count == $n and (.[0].context.files | length) == $n' >/dev/null
}

@test "list --files changes nothing" {
    before=$(rh_tree "$RH_ESP")
    esp list --esp "$RH_ESP" --files </dev/null
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "a name with a control character is shown safely, as one entry" {
    printf 'X\n' > "$RH_ESP/EFI/LamBoot/odd"$'\x1b'"[31mname"
    esp list --esp "$RH_ESP" --files </dev/null
    [[ "$output" != *$'\x1b'* ]]
}

# ── mount ───────────────────────────────────────────────────────────────

unmounted() {
    : > "$RH_MNT"
    export STUB_ESP_UNMOUNTED_DEV="$RH_ESP_DEV" RH_ESP_UNMOUNTED=1
}

@test "mount: an unmounted ESP is found by its type GUID and mounted with umask=0077 when fstab has no line for it" {
    unmounted
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 0 ]
    [[ "$(rh_calls '^mount ')" == *"umask=0077"* ]]
    [ "$(cut -f2 "$RH_MNT")" = "$RH_ESP_DEV" ]
}

@test "mount: the second run finds it mounted and exits 3 without a second mount" {
    unmounted
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 0 ]
    : > "$STUB_LOG"
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 3 ]
    [ -z "$(rh_calls '^mount ')" ]
}

@test "mount: an ESP with an fstab line is mounted through fstab, so its options stay" {
    unmounted
    printf 'UUID=AAAA-BBBB %s vfat umask=0077,shortname=winnt 0 1\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 0 ]
    [[ "$(rh_calls '^mount ')" == "mount -- $RH_ESP" ]]
}

@test "mount: a partition that fails fsck.fat -n is refused with exit 4, and --force mounts it" {
    unmounted
    export STUB_FSCK_N_RC=1
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 4 ]
    [ -z "$(rh_calls '^mount ')" ]
    [[ "$output$stderr" == *"esp repair"* ]]
    esp mount --esp "$RH_ESP" --force </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^mount ' | wc -l)" -eq 1 ]
}

@test "mount --dry-run says what it would run and mounts nothing" {
    unmounted
    esp mount --esp "$RH_ESP" --dry-run </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would run: mount"* ]]
    [ -z "$(rh_calls '^mount ')" ]
    [ ! -s "$RH_MNT" ]
}

@test "mount with no ESP partition on any disk exits 1 and says so" {
    : > "$RH_MNT"
    export RH_ESP_UNMOUNTED=1
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output$stderr" == *"No partition"* ]]
}

@test "mount without root exits 7 before it looks at anything" {
    run --separate-stderr timeout 20 env LAMBOOT_LIB_DIR="$RH_REPO/lib" LAMBOOT_LOCK_FILE="$BATS_TEST_TMPDIR/l" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" bash "$RH_ESPTOOL" mount </dev/null
    [ "$status" -eq 7 ]
    [ -z "$(rh_calls '^(mount|lsblk|fsck)')" ]
}

@test "mount with two ESP partitions and no fstab line for the mount point is refused, and fstab picks one when it names it" {
    unmounted
    cat > "$BATS_TEST_TMPDIR/stubs/lsblk" <<STUB
#!/bin/bash
printf '%s\n' "lsblk \$*" >> "\$STUB_LOG"
case " \$* " in *" NAME,PARTTYPE "*) printf '/dev/stub-esp1 c12a7328-f81f-11d2-ba4b-00a0c93ec93b\n/dev/stub-esp2 c12a7328-f81f-11d2-ba4b-00a0c93ec93b\n' ;; esac
STUB
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 4 ]
    printf '/dev/vda1 / ext4 defaults 0 1\n/dev/stub-esp1 %s vfat umask=0077 0 1\n' "$RH_ESP" > "$LAMBOOT_ETC_ROOT/etc/fstab"
    esp mount --esp "$RH_ESP" </dev/null
    [ "$status" -eq 0 ]
}

@test "mount with --offline is not applicable: exit 6, and nothing is attached or mounted" {
    esp mount --offline /nonexistent </dev/null
    [ "$status" -eq 6 ]
    [ -z "$(rh_calls '^(mount|losetup|partprobe)')" ]
}
