#!/usr/bin/env bats
# lamboot-diagnose compares the installed kernels with the boot entries and
# checks the files each entry names (LAB-10). The trees are the lab guests',
# so the numbers are what the machine had: VM 130 had six kernels and two
# entries, VM 392 had LamBoot's two entries with no initrd line.

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness

setup() {
    lbt_need jq
    dc_isolate
}

@test "six kernels and two entries: the other four are named (LAB-10, VM 130)" {
    dc_scan diagnose-opensuse-130-btrfs --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.kernel_coverage") | .severity == "warning" and .status == "warn" and .context.uncovered == 4 and .context.kernels == 6 and (.message | test("160000.32")) and (.message | test("160000.41")) and (.message | test("160000.26") | not)' >/dev/null
}

@test "every kernel has an entry on the guests where that is true (VM 370, 101, 140, 391)" {
    local name
    for name in diagnose-debian-370-shim-grub diagnose-arch-101-grub diagnose-fedora-140-setupmode diagnose-fedora-391-sdboot diagnose-ubuntu-120; do
        rm -rf "$BATS_TEST_TMPDIR/fx"
        dc_scan "$name" --category bls
        echo "$output" | jq -e '.findings[] | select(.id == "bls.kernel_coverage") | .status == "pass"' >/dev/null || { echo "$name" >&2; return 1; }
        echo "$output" | jq -e '[.findings[] | select(.id == "bls.entry_files" or .id == "bls.entry_initrd")] | length == 0' >/dev/null || { echo "$name" >&2; return 1; }
    done
}

@test "a system with no entries and kernels in /boot only (GRUB) gets no coverage finding" {
    dc_prepare diagnose-ubuntu-120
    rm -f "$BATS_TEST_TMPDIR/fx/esp/loader/entries/"*.conf
    dc_run --category bls
    [ "$(dc_fjq 'select(.id == "bls.kernel_coverage") | .id' | wc -l)" -eq 0 ]
}

@test "kernels that only an entry can reach, with no entries at all, are all uncovered" {
    dc_prepare diagnose-fedora-391-sdboot
    rm -f "$BATS_TEST_TMPDIR/fx/esp/loader/entries/"*.conf
    dc_run --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.kernel_coverage") | .status == "warn" and .context.uncovered == 2' >/dev/null
}

@test "an entry whose kernel or initrd file is gone is named, with the path (VM 201's rescue entry)" {
    dc_scan diagnose-fedora-201 --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.entry_files" and (.title | test("0-rescue"))) | .status == "warn" and (.message | test("0-rescue/linux"))' >/dev/null
    dc_prepare diagnose-ubuntu-120
    rm -f "$BATS_TEST_TMPDIR/fx/root/boot/initrd.img-7.0.0-38-generic"
    dc_run --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.entry_files") | (.context.missing | test("initrd /boot/initrd.img-7.0.0-38-generic"))' >/dev/null
}

@test "a GRUB variable in an initrd line is not a missing file" {
    dc_prepare diagnose-fedora-201
    dc_run --category bls
    # The entry for 6.19.12 ends its initrd line with $tuned_initrd.
    [ "$(dc_fjq 'select(.id == "bls.entry_files" and (.title | test("6.19.12"))) | .id' | wc -l)" -eq 0 ]
}

@test "LamBoot's two Arch entries with no initrd line are a warning with the evidence (lamboot/bug/32, VM 392)" {
    dc_scan diagnose-arch-392-lamboot-entries --category bls
    [ "$(dc_fjq 'select(.id == "bls.entry_initrd") | .status' | sort -u)" = "warn" ]
    [ "$(dc_fjq 'select(.id == "bls.entry_initrd") | .severity' | sort -u)" = "warning" ]
    [ "$(dc_fjq 'select(.id == "bls.entry_initrd") | .id' | wc -l)" -eq 2 ]
    echo "$output" | jq -e '[.findings[] | select(.id == "bls.entry_initrd")][0].message | test("has no initrd line and no initramfs is built into the kernel image") and test("root=UUID")' >/dev/null
    [ "$status" -eq 0 ]
}

@test "an entry that omits an initrd sitting next to its kernel says so" {
    dc_prepare diagnose-arch-101-grub
    printf 'title t\nlinux /vmlinuz-linux\noptions root=/dev/sda2 rw\n' > "$BATS_TEST_TMPDIR/fx/root/boot/loader/entries/noinit.conf"
    dc_run --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.entry_initrd") | (.message | test("initramfs-linux.img sits next to the kernel"))' >/dev/null
}

@test "an entry with no initrd line whose root is a device path and no initramfs is left alone" {
    dc_prepare diagnose-arch-392-lamboot-entries
    for f in "$BATS_TEST_TMPDIR"/fx/esp/loader/entries/*.conf; do
        python3 -I -c 'import sys; p=sys.argv[1]; s=open(p).read().replace("root=UUID=bfada2e1-70b7-4ca9-a89b-061ccff27982","root=/dev/sda2"); open(p,"w").write(s)' "$f"
    done
    dc_run --category bls
    [ "$(dc_fjq 'select(.id == "bls.entry_initrd") | .id' | wc -l)" -eq 0 ]
}

@test "the entry findings carry a fix: lamboot-install --update when LamBoot is installed, text otherwise" {
    dc_scan diagnose-arch-392-lamboot-entries --category bls
    echo "$output" | jq -e '[.findings[] | select(.id == "bls.entry_initrd")][0].remediation | .action == ["lamboot-install","--update"] and .risk == "moderate"' >/dev/null
    dc_scan diagnose-opensuse-130-btrfs --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.kernel_coverage") | .remediation | .action == ["lamboot-install","--update"]' >/dev/null
    rm -rf "$BATS_TEST_TMPDIR/fx"
    dc_prepare diagnose-opensuse-130-btrfs
    rm -rf "$BATS_TEST_TMPDIR/fx/esp/EFI/LamBoot"
    dc_run --category bls
    echo "$output" | jq -e '.findings[] | select(.id == "bls.kernel_coverage") | (.remediation.action == null) and (.remediation.command | test("kernel-install"))' >/dev/null
}

@test "entries on an ESP this user can't list are a requires-root skip, not 'no entries' (VM 370 as a user)" {
    [ "$EUID" -ne 0 ] || skip "a root run reads everything"
    dc_prepare diagnose-debian-370-shim-grub
    chmod 000 "$BATS_TEST_TMPDIR/fx/esp"
    dc_run --category bls --category kernel
    chmod 755 "$BATS_TEST_TMPDIR/fx/esp"
    echo "$output" | jq -e '.findings[] | select(.id == "bls.count") | .status == "skip" and .context.reason == "requires root"' >/dev/null
    [ "$(dc_fjq 'select(.id == "bls.kernel_coverage") | .id' | wc -l)" -eq 0 ]
    echo "$output" | jq -e '.findings[] | select(.id == "kernel.count") | .status == "pass" and .context.total == 6' >/dev/null
    [ "$status" -eq 0 ]
}
