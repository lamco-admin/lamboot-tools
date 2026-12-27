#!/usr/bin/env bats
# The fstab ESP check reads the line that mounts the ESP, not a comment that
# mentions it (T2-07). VM 370's fstab, like every Debian installer's, has
# "# /boot/efi was on /dev/sda1 during installation" above the real line.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

# set_fstab LINE...: the fixture's fstab, the installer's comment kept.
set_fstab() {
    local f="$BATS_TEST_TMPDIR/fx/root/etc/fstab" l
    printf '# /boot/efi was on /dev/sda1 during installation\n' > "$f"
    for l in "$@"; do printf '%s\n' "${l//@ESP@/$BATS_TEST_TMPDIR/fx/esp}" >> "$f"; done
}

@test "the installer's comment is not the ESP's line: with the real line gone, 'ESP not in fstab' is said (T2-07)" {
    dc_prepare diagnose-debian-370-shim-grub
    set_fstab 'UUID=4a9f6c93-f81e-4736-982a-bea00129918b / ext4 errors=remount-ro 0 1'
    dc_run --category fstab
    echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "fail" and .severity == "warning" and .title == "ESP not in fstab"' >/dev/null
}

@test "a /dev path on the ESP's own line is a warning even with the comment above it" {
    dc_prepare diagnose-debian-370-shim-grub
    set_fstab 'UUID=4a9f6c93-f81e-4736-982a-bea00129918b / ext4 defaults 0 1' '/dev/sda1 @ESP@ vfat umask=0077 0 1'
    dc_run --category fstab
    echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_uuid_form") | .status == "warn"' >/dev/null
}

@test "UUID, PARTUUID, LABEL and by-id forms of the ESP line all pass" {
    local spec
    for spec in 'UUID=A4EE-967C' 'PARTUUID=11111111-2222-3333-4444-555555555555' 'LABEL=EFI' 'PARTLABEL=ESP' '/dev/disk/by-uuid/A4EE-967C'; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_prepare diagnose-debian-370-shim-grub
        set_fstab 'UUID=4a9f6c93-f81e-4736-982a-bea00129918b / ext4 defaults 0 1' "$spec @ESP@ vfat umask=0077 0 1"
        dc_run --category fstab
        echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "pass"' >/dev/null || { echo "$spec" >&2; return 1; }
        [ "$(dc_fjq 'select(.id == "fstab.esp_uuid_form") | .id' | wc -l)" -eq 0 ]
    done
}

@test "the ESP's fstab line is found at /efi and at /boot too" {
    dc_prepare diagnose-arch-392-uki
    dc_run --category fstab
    echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "pass"' >/dev/null
}

@test "a commented-out ESP line alone doesn't count" {
    dc_prepare diagnose-debian-370-shim-grub
    set_fstab 'UUID=4a9f6c93-f81e-4736-982a-bea00129918b / ext4 defaults 0 1' '#UUID=A4EE-967C @ESP@ vfat umask=0077 0 1'
    dc_run --category fstab
    echo "$output" | jq -e '.findings[] | select(.id == "fstab.esp_entry") | .status == "fail"' >/dev/null
}
