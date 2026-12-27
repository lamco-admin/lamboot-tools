#!/usr/bin/env bats
# lamboot-diagnose counts kernels and bootloaders on every boot layout the lab
# has seen. Each fixture tree is built from the ground-truth files of one real
# guest (lab-captures, 2026-12-24); the numbers below are what the system
# itself shows (ls /boot, bootctl, the ESP tree), not what an older diagnose
# printed. Nothing here reads the machine the tests run on.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

# kernels NAME: "total legacy uki" from kernel.count's context.
kernels() { dc_fjq 'select(.id == "kernel.count") | .context | "\(.total) \(.legacy) \(.uki)"'; }
loaders() { dc_fjq 'select(.id == "bootloader.count") | .context.loaders | join(",")'; }
no_false_critical() {
    [ "$(dc_fjq 'select(.severity == "critical") | .id' | wc -l)" -eq 0 ]
}

@test "Debian with shim and GRUB (VM 370): six kernels, LamBoot and GRUB" {
    dc_scan diagnose-debian-370-shim-grub --category kernel --category bootloader
    [ "$(kernels)" = "6 6 0" ]
    [ "$(loaders)" = "lamboot,grub" ]
    no_false_critical
}

@test "Fedora with GRUB and BLS (VM 140): the kernel and its rescue image, GRUB behind shim" {
    dc_scan diagnose-fedora-140-setupmode --category kernel --category bootloader
    [ "$(kernels)" = "2 2 0" ]
    [ "$(loaders)" = "grub" ]
    no_false_critical
}

@test "Fedora with LamBoot and GRUB (VM 201): three kernels, LamBoot and GRUB" {
    dc_scan diagnose-fedora-201 --category kernel --category bootloader
    [ "$(kernels)" = "3 3 0" ]
    [ "$(loaders)" = "lamboot,grub" ]
}

@test "Arch with GRUB (VM 101): one kernel however many entries name it" {
    dc_scan diagnose-arch-101-grub --category kernel --category bootloader --category bls
    [ "$(kernels)" = "1 1 0" ]
    # BOOTX64.EFI is a copy of arch/grubx64.efi, not a third loader.
    [ "$(loaders)" = "lamboot,grub" ]
    [ "$(dc_fjq 'select(.id == "bls.count") | .context.total')" = "2" ]
    no_false_critical
}

@test "openSUSE Leap 16 on btrfs (VM 130): six kernels, LamBoot and GRUB" {
    dc_scan diagnose-opensuse-130-btrfs --category kernel --category bootloader
    [ "$(kernels)" = "6 6 0" ]
    [ "$(loaders)" = "lamboot,grub" ]
}

@test "Ubuntu (VM 120): three kernels, LamBoot and GRUB" {
    dc_scan diagnose-ubuntu-120 --category kernel --category bootloader
    [ "$(kernels)" = "3 3 0" ]
    [ "$(loaders)" = "lamboot,grub" ]
}

@test "Fedora 45 with systemd-boot and the kernels on the ESP (VM 391): no false critical (T2-09)" {
    dc_scan diagnose-fedora-391-sdboot --category kernel --category bootloader --category bls
    [ "$status" -eq 0 ]
    [ "$(kernels)" = "2 2 0" ]
    [ "$(loaders)" = "systemd-boot" ]
    no_false_critical
    [ "$(dc_fjq 'select(.id == "kernel.count") | .status')" = "pass" ]
}

@test "Arch with only a UKI, ESP at /boot (VM 392): one kernel, not one legacy and one UKI" {
    dc_scan diagnose-arch-392-uki --category kernel --category bootloader
    [ "$(kernels)" = "1 0 1" ]
    [ "$(loaders)" = "systemd-boot" ]
    no_false_critical
}

@test "Arch with only a UKI: the initramfs inside the UKI is not reported missing (LABN-04)" {
    dc_scan diagnose-arch-392-uki --category kernel
    [ "$(dc_fjq 'select(.id == "kernel.initrd" and .status == "warn") | .id' | wc -l)" -eq 0 ]
    [ "$(dc_fjq 'select(.id == "kernel.initrd") | .status')" = "pass" ]
}

@test "a kernel and the UKI built from it are one kernel: a preset names the pair, or the UKI name holds the version" {
    dc_prepare diagnose-arch-392-uki
    rm -f "$BATS_TEST_TMPDIR/fx/root/etc/mkinitcpio.d/linux.preset"
    mv "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/arch-linux.efi" "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/arch-linux.efi.keep"
    : > "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/arch-linux.efi"
    dc_run --category kernel
    [ "$(kernels)" = "1 0 1" ]
    rm -f "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/arch-linux.efi"*
    : > "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/other-6.1.0.efi"
    : > "$BATS_TEST_TMPDIR/fx/esp/vmlinuz-6.1.0"
    dc_run --category kernel
    # vmlinuz-linux and vmlinuz-6.1.0 are two files; the 6.1.0 UKI is the second one's.
    [ "$(kernels)" = "2 1 1" ]
}

@test "a UKI that no kernel image explains is its own kernel" {
    dc_prepare diagnose-arch-392-uki
    : > "$BATS_TEST_TMPDIR/fx/esp/EFI/Linux/lts-fallback.efi"
    dc_run --category kernel
    [ "$(kernels)" = "2 0 2" ]
}

@test "a kernel that only a BLS linux line names is counted, wherever the line points" {
    dc_prepare diagnose-fedora-391-sdboot
    rm -rf "$BATS_TEST_TMPDIR/fx/esp/fbe49b20143341459f1742c282c002a3"
    mkdir -p "$BATS_TEST_TMPDIR/fx/root/boot/kernels/k1" "$BATS_TEST_TMPDIR/fx/esp/where"
    : > "$BATS_TEST_TMPDIR/fx/root/boot/kernels/k1/vmlinuz"
    : > "$BATS_TEST_TMPDIR/fx/esp/where/linux"
    printf 'title one\nlinux /boot/kernels/k1/vmlinuz\n' > "$BATS_TEST_TMPDIR/fx/esp/loader/entries/one.conf"
    printf 'title two\nlinux /where/linux\n' > "$BATS_TEST_TMPDIR/fx/esp/loader/entries/two.conf"
    rm -f "$BATS_TEST_TMPDIR/fx/esp/loader/entries/fbe49b20143341459f1742c282c002a3-"*
    dc_run --category kernel
    [ "$(kernels)" = "2 2 0" ]
}

@test "the ESP's kernel directories are found with the ESP at /boot/efi, /efi or /boot" {
    dc_prepare diagnose-fedora-391-sdboot
    dc_run --category kernel
    [ "$(kernels)" = "2 2 0" ]
    # /boot is the ESP itself: the same tree viewed from the root filesystem.
    rm -rf "$BATS_TEST_TMPDIR/fx/root/boot"
    ln -s "$BATS_TEST_TMPDIR/fx/esp" "$BATS_TEST_TMPDIR/fx/root/boot"
    dc_run --category kernel
    [ "$(kernels)" = "2 2 0" ]
}

@test "bootloader.count knows GRUB under EFI/GRUB and EFI/<anything>, not only the nine distro names" {
    dc_prepare diagnose-fedora-140-setupmode
    mv "$BATS_TEST_TMPDIR/fx/esp/EFI/fedora" "$BATS_TEST_TMPDIR/fx/esp/EFI/GRUB"
    dc_run --category bootloader
    [ "$(loaders)" = "grub" ]
    mv "$BATS_TEST_TMPDIR/fx/esp/EFI/GRUB" "$BATS_TEST_TMPDIR/fx/esp/EFI/someoddname"
    dc_run --category bootloader
    [ "$(loaders)" = "grub" ]
}

# limine.conf is what Limine reads since version 8, in any of these places; its
# program has no fixed name (Limine's CONFIG.md, and 12.12.0's own BOOTX64.EFI).
@test "Limine is known by its program under any name, and by limine.conf in each place it reads" {
    dc_prepare diagnose-fedora-391-sdboot
    local esp="$BATS_TEST_TMPDIR/fx/esp" where
    rm -rf "$esp/EFI"
    for where in EFI/arch-limine boot/limine boot limine .; do
        mkdir -p "$esp/$where" "$esp/EFI"
        printf 'timeout: 5\n' > "$esp/$where/limine.conf"
        dc_run --category bootloader
        [ "$(loaders)" = "limine" ] || { echo "$where: $(loaders)" >&2; return 1; }
        rm "$esp/$where/limine.conf"
    done
    mkdir -p "$esp/EFI/arch-limine"
    python3 "$BATS_TEST_DIRNAME/fixtures/small/diagnose-common/make-loader.py" "$esp/EFI/arch-limine/BOOTX64.EFI" --ascii 'limine:config:'
    dc_run --category bootloader
    [ "$(loaders)" = "limine" ]
    [[ "$(dc_fjq 'select(.id == "bootloader.limine.present") | .message')" == *"EFI/arch-limine/BOOTX64.EFI"* ]]
}

@test "a bare EFI/BOOT fallback is a bootloader, and an ESP with no EFI binary at all is the critical" {
    dc_prepare diagnose-fedora-391-sdboot
    rm -rf "$BATS_TEST_TMPDIR/fx/esp/EFI/systemd"
    dc_run --category bootloader
    [ "$(dc_fjq 'select(.id == "bootloader.count") | .status')" = "pass" ]
    [ "$(loaders)" = "fallback" ]
    rm -rf "$BATS_TEST_TMPDIR/fx/esp/EFI"
    dc_run --category bootloader
    [ "$(dc_fjq 'select(.id == "bootloader.count") | .severity')" = "critical" ]
}

@test "EFI binaries nobody recognizes are not proof that nothing boots" {
    dc_prepare diagnose-fedora-391-sdboot
    rm -rf "$BATS_TEST_TMPDIR/fx/esp/EFI"
    mkdir -p "$BATS_TEST_TMPDIR/fx/esp/EFI/odd"
    : > "$BATS_TEST_TMPDIR/fx/esp/EFI/odd/loader.efi"
    dc_run --category bootloader
    [ "$(dc_fjq 'select(.id == "bootloader.count") | .severity')" != "critical" ]
}

@test "no kernel anywhere on a layout that was read in full is still the critical" {
    dc_prepare diagnose-fedora-140-setupmode
    rm -f "$BATS_TEST_TMPDIR/fx/root/boot/"vmlinuz-* "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/"*.conf
    dc_run --category kernel
    [ "$(dc_fjq 'select(.id == "kernel.count") | .severity')" = "critical" ]
}

@test "no kernel because /boot is a separate partition that isn't mounted is a skip, not a critical" {
    dc_prepare diagnose-fedora-140-setupmode
    rm -f "$BATS_TEST_TMPDIR/fx/root/boot/"vmlinuz-*
    export DC_BOOT_UNMOUNTED=1
    dc_run --category kernel
    [ "$(dc_fjq 'select(.id == "kernel.count") | .severity')" = "info" ]
    [ "$(dc_fjq 'select(.id == "kernel.count") | .status')" = "skip" ]
}

@test "every layout's --json output parses with python -I -m json.tool and validates against the envelope schema" {
    local name
    for name in diagnose-debian-370-shim-grub diagnose-arch-101-grub diagnose-opensuse-130-btrfs \
                diagnose-fedora-391-sdboot diagnose-arch-392-uki diagnose-ubuntu-120 \
                diagnose-fedora-140-setupmode diagnose-fedora-201; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_scan "$name"
        printf '%s' "$output" | python3 -I -m json.tool >/dev/null
        printf '%s' "$output" > "$BATS_TEST_TMPDIR/env.json"
        run python3 -I "$BATS_TEST_DIRNAME/support/jsonschema_lite.py" "$BATS_TEST_DIRNAME/../lib/lamboot-envelope.schema.json" "$BATS_TEST_TMPDIR/env.json"
        [ "$status" -eq 0 ] || { echo "$name: $output" >&2; return 1; }
    done
}

@test "bootloader.layout recognizes each layout and names where its kernels come from (D6 check 7)" {
    dc_scan diagnose-fedora-391-sdboot --category bootloader
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.layout") | .status == "pass" and (.title | test("systemd-boot")) and (.context.kernel_sources | index("directory") != null and index("bls") != null)' >/dev/null
    dc_scan diagnose-arch-392-uki --category bootloader
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.layout") | (.title | test("systemd-boot")) and (.context.kernel_sources | index("uki") != null)' >/dev/null
    dc_scan diagnose-arch-101-grub --category bootloader
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.layout") | (.title | test("lamboot \\+ grub")) and (.context.kernel_sources | index("image") != null and index("bls") != null)' >/dev/null
    dc_scan diagnose-debian-370-shim-grub --category bootloader
    echo "$output" | jq -e '.findings[] | select(.id == "bootloader.layout") | .context.bls_entries == 6' >/dev/null
}

@test "every error or critical finding carries a fix with a summary (T5-13)" {
    local n
    dc_prepare diagnose-opensuse-130-btrfs
    set_sb_on() { dc_write_efivar "$BATS_TEST_TMPDIR/fx/efivars" SecureBoot 1; }
    set_sb_on
    dc_run
    echo "$output" | jq -e '[.findings[] | select(.severity == "error" or .severity == "critical")] | length >= 1' >/dev/null
    echo "$output" | jq -e '[.findings[] | select(.severity == "error" or .severity == "critical") | .remediation.summary | length > 0] | all' >/dev/null
    dc_prepare diagnose-fedora-140-setupmode
    find "$BATS_TEST_TMPDIR/fx/esp/EFI" -iname '*.efi' -delete
    rm -f "$BATS_TEST_TMPDIR/fx/root/boot/"vmlinuz-* "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/"*.conf
    dc_run
    echo "$output" | jq -e '[.findings[] | select(.severity == "critical")] | length >= 2' >/dev/null
    echo "$output" | jq -e '[.findings[] | select(.severity == "error" or .severity == "critical") | .remediation.summary | length > 0] | all' >/dev/null
}

@test "a kernel-less ESP-less fixture still gives a reinstall hint for the distribution, as text" {
    dc_prepare diagnose-fedora-140-setupmode
    rm -f "$BATS_TEST_TMPDIR/fx/root/boot/"vmlinuz-* "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/"*.conf
    dc_run --category kernel
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .remediation.command | test("dnf reinstall kernel-core")' >/dev/null
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .remediation.action == null' >/dev/null
}
