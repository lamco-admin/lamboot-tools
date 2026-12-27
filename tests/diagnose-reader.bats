#!/usr/bin/env bats
# GRUB's default entry and command-line drift, read through lamboot-reader and
# the bridge that finds it (M8). The reader is the pinned binary in vendor/,
# run on grub.cfg, /etc/default/grub and grubenv files of the fixture tree.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    [ "$(uname -m)" = x86_64 ] || skip "the vendored reader in this tree is the x86_64 build"
    READER="$DC_REPO/vendor/bin/x86_64/lamboot-reader"
    [ -x "$READER" ] || skip "no vendored lamboot-reader"
    dc_isolate
    export LAMBOOT_DIAGNOSE_READER="$READER"
}

f() { printf '%s' "$output" | jq -r --arg id "$1" ".findings[] | select(.id == \$id) | $2"; }

# grub_tree CMDLINE_DEFAULT: a GRUB configuration in the fixture root.
grub_tree() {
    local root="$BATS_TEST_TMPDIR/fx/root"
    mkdir -p "$root/boot/grub" "$root/etc/default"
    cat > "$root/boot/grub/grub.cfg" <<'CFG'
set default="0"
menuentry 'Debian GNU/Linux' --class debian --id 'gnulinux-simple-aaaa' {
	linux	/boot/vmlinuz-6.12.0-amd64 root=UUID=aaaa ro quiet
	initrd	/boot/initrd.img-6.12.0-amd64
}
menuentry 'Debian GNU/Linux, with Linux 6.11' --id 'gnulinux-6.11-advanced-aaaa' {
	linux	/boot/vmlinuz-6.11.0-amd64 root=UUID=aaaa ro quiet
	initrd	/boot/initrd.img-6.11.0-amd64
}
CFG
    printf 'GRUB_DEFAULT=0\nGRUB_CMDLINE_LINUX_DEFAULT="%s"\nGRUB_CMDLINE_LINUX=""\n' "$1" > "$root/etc/default/grub"
    { printf '# GRUB Environment Block\n'; head -c 900 /dev/zero | tr '\0' '#'; } > "$root/boot/grub/grubenv"
}

@test "the entry GRUB would boot is reported, with its kernel" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f bootloader.grub.default_entry '.context.title')" = "Debian GNU/Linux" ]
    [ "$(f bootloader.grub.default_entry '.context.kernel')" = "/boot/vmlinuz-6.12.0-amd64" ]
}

@test "a command line that has drifted from /etc/default/grub is a warning naming the difference" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree "quiet splash"
    dc_run --category bootloader
    [ "$(f bootloader.grub.cmdline_drift '"\(.severity) \(.status)"')" = "warning warn" ]
    [[ "$(f bootloader.grub.cmdline_drift '.message')" == *"splash"* ]]
    [ "$(f bootloader.grub.cmdline_drift '.context.missing_from_effective[0]')" = "splash" ]
    [[ "$(f bootloader.grub.cmdline_drift '.remediation.summary')" == *"update-grub"* ]]
    [ "$(f bootloader.grub.cmdline_drift '.remediation.action')" = "null" ]
}

@test "a command line that matches is a pass" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    dc_run --category bootloader
    [ "$(f bootloader.grub.cmdline_drift '"\(.severity) \(.status)"')" = "info pass" ]
}

@test "a GRUB selector that matches nothing is a warning that carries the reader's own words" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    printf 'GRUB_DEFAULT=7\nGRUB_CMDLINE_LINUX_DEFAULT="quiet"\n' > "$BATS_TEST_TMPDIR/fx/root/etc/default/grub"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.severity')" = "warning" ]
    [ "$(f bootloader.grub.default_entry '.title')" = "GRUB's default selector doesn't name an entry" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"matched no menu item"* ]]
}

@test "an unreadable GRUB configuration is a skip with the reader's reason" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    printf 'not a grubenv\n' > "$BATS_TEST_TMPDIR/fx/root/boot/grub/grubenv"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.status')" = "skip" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"grubenv"* ]]
}

@test "no reader installed is a skip that says so, and an override in a writable directory is refused" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    export LAMBOOT_DIAGNOSE_READER="$BATS_TEST_TMPDIR/not-there"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.status')" = "skip" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"lamboot-reader isn't installed"* ]]
    mkdir -p "$BATS_TEST_TMPDIR/open"; chmod 777 "$BATS_TEST_TMPDIR/open"
    cp "$READER" "$BATS_TEST_TMPDIR/open/lamboot-reader"
    export LAMBOOT_DIAGNOSE_READER="$BATS_TEST_TMPDIR/open/lamboot-reader"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.status')" = "skip" ]
}

@test "a system without GRUB has neither finding" {
    dc_prepare diagnose-fedora-391-sdboot
    dc_run --category bootloader
    [ -z "$(f bootloader.grub.default_entry '.id')" ]
    [ -z "$(f bootloader.grub.cmdline_drift '.id')" ]
}

@test "the bridge finds grub.cfg under a Fedora-style /boot/grub2 and under an offline root" {
    local root="$BATS_TEST_TMPDIR/r"
    mkdir -p "$root/boot/grub2" "$root/etc/default"
    : > "$root/boot/grub2/grub.cfg"
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; source "$1/lib/lamboot-reader-bridge.sh"; reader_find_config "$2" && printf "%s\n" "$READER_GRUB_CFG"' _ "$DC_REPO" "$root"
    [ "$status" -eq 0 ]
    [ "$output" = "$root/boot/grub2/grub.cfg" ]
    run bash -c 'source "$1/lib/lamboot-toolkit-lib.sh"; source "$1/lib/lamboot-reader-bridge.sh"; reader_find_config "$2"' _ "$DC_REPO" "$BATS_TEST_TMPDIR/empty-root"
    [ "$status" -ne 0 ]
}

# The three shapes a real system's files take, read by the vendored reader.

# fedora_tree: /boot/grub2 and blscfg, so the only menuentry is the firmware's.
fedora_tree() {
    local root="$BATS_TEST_TMPDIR/fx/root"
    rm -rf "$root/boot/grub"
    mkdir -p "$root/boot/grub2" "$root/etc/default"
    cat > "$root/boot/grub2/grub.cfg" <<'CFG'
set default="${saved_entry}"
insmod blscfg
blscfg
menuentry 'UEFI Firmware Settings' $menuentry_id_option 'uefi-firmware' {
	fwsetup
}
CFG
    printf 'GRUB_DEFAULT=saved\nGRUB_CMDLINE_LINUX="rhgb quiet"\nGRUB_ENABLE_BLSCFG=true\n' > "$root/etc/default/grub"
    { printf '# GRUB Environment Block\nsaved_entry=abc-6.18.0\n'; head -c 900 /dev/zero | tr '\0' '#'; } > "$root/boot/grub2/grubenv"
}

# opensuse_tree: /boot/grub2 with classic entries the file spells out.
opensuse_tree() {
    local root="$BATS_TEST_TMPDIR/fx/root"
    rm -rf "$root/boot/grub"
    mkdir -p "$root/boot/grub2" "$root/etc/default"
    cat > "$root/boot/grub2/grub.cfg" <<'CFG'
set default="${saved_entry}"
menuentry 'openSUSE Tumbleweed' --class opensuse $menuentry_id_option 'gnulinux-simple-bbbb' {
	linuxefi /boot/vmlinuz-6.18.0-1-default root=UUID=bbbb splash=silent quiet
	initrdefi /boot/initrd-6.18.0-1-default
}
CFG
    printf 'GRUB_DEFAULT=saved\nGRUB_CMDLINE_LINUX_DEFAULT="splash=silent quiet"\n' > "$root/etc/default/grub"
    { printf '# GRUB Environment Block\n'; head -c 900 /dev/zero | tr '\0' '#'; } > "$root/boot/grub2/grubenv"
}

@test "a Fedora-shaped system with blscfg is not readable, with the reason, and no entry is named" {
    dc_prepare diagnose-debian-370-shim-grub
    fedora_tree
    dc_run --category bootloader
    local id
    for id in bootloader.grub.default_entry bootloader.grub.cmdline_drift; do
        [ "$(f "$id" '"\(.severity) \(.status)"')" = "info skip" ]
        [ "$(f "$id" '.context.reason')" = "blscfg-unread" ]
        [[ "$(f "$id" '.message')" == "Not readable on this system"* ]]
    done
    [[ "$output" != *"UEFI Firmware Settings"* ]]
}

@test "an openSUSE-shaped system is read from /boot/grub2" {
    dc_prepare diagnose-debian-370-shim-grub
    opensuse_tree
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f bootloader.grub.default_entry '.context.title')" = "openSUSE Tumbleweed" ]
    [ "$(f bootloader.grub.cmdline_drift '"\(.severity) \(.status)"')" = "info pass" ]
}

@test "blscfg beside entries of the file's own: a sound answer is a pass that keeps the reader's warning" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    printf 'blscfg\n' >> "$BATS_TEST_TMPDIR/fx/root/boot/grub/grub.cfg"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '"\(.severity) \(.status)"')" = "info pass" ]
    [ "$(f bootloader.grub.default_entry '.context.title')" = "Debian GNU/Linux" ]
    [[ "$(f bootloader.grub.default_entry '.context.reader_warnings[0]')" == *"unsupported construct"* ]]
}

@test "a grub.cfg naming another default than /etc/default/grub is a warning of its own" {
    dc_prepare diagnose-debian-370-shim-grub
    grub_tree quiet
    printf 'GRUB_DEFAULT=1\nGRUB_CMDLINE_LINUX_DEFAULT="quiet"\n' > "$BATS_TEST_TMPDIR/fx/root/etc/default/grub"
    dc_run --category bootloader
    [ "$(f bootloader.grub.default_entry '.severity')" = "warning" ]
    [ "$(f bootloader.grub.default_entry '.title')" = "grub.cfg and /etc/default/grub name different default entries" ]
}

@test "a GRUB directory the user can't search is the reader's reason, not a missing grub.cfg" {
    [ "$(id -u)" -ne 0 ] || skip "root searches every directory"
    dc_prepare diagnose-debian-370-shim-grub
    opensuse_tree
    chmod 000 "$BATS_TEST_TMPDIR/fx/root/boot/grub2"
    dc_run --category bootloader
    chmod 755 "$BATS_TEST_TMPDIR/fx/root/boot/grub2"
    [ "$(f bootloader.grub.default_entry '.status')" = "skip" ]
    [[ "$(f bootloader.grub.default_entry '.message')" == *"ermission denied"* ]]
}
