#!/usr/bin/env bats
# The captured sample outputs in docs/handoff/samples are runs of the tools
# against the fixture trees (built from real lab guests), with the run's own
# paths and times taken out. With LAMBOOT_WRITE_SAMPLES=DIR this file writes the
# samples into DIR; without it, it proves the committed samples equal a fresh run.
#
#   LAMBOOT_WRITE_SAMPLES=docs/handoff/samples bats tests/findings-samples.bats

bats_require_minimum_version 1.5.0
load fixtures/small/diagnose-common/harness
load fixtures/small/migrate-harness/helpers
load fixtures/small/backup-harness/helpers

SAMPLES="$BATS_TEST_DIRNAME/../docs/handoff/samples"

load support/dev-only

setup() {
    lbt_need python3
}

# sample NAME: take the text on stdin, make it stable, then write or compare.
sample() {
    local name="$1" text
    text=$(python3 -I -c '
import os, re, sys
t = sys.stdin.read()
t = t.replace(os.environ["BATS_TEST_TMPDIR"] + "/fx/esp", "/boot/efi")
t = t.replace(os.environ["BATS_TEST_TMPDIR"] + "/esp", "/boot/efi")
t = t.replace(os.environ["BATS_TEST_TMPDIR"], "/tmp/work")
t = re.sub(r"\x1b\[[0-9;]*m", "", t)
t = re.sub(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:Z-]+", "TIMESTAMP", t)
# The tools read the distribution of the machine they run on; the samples were
# captured on Debian 13 and the suite also runs elsewhere (the CI runner is Ubuntu).
t = re.sub(r"(?m)^(info: Distribution: ).*$", r"\g<1>debian 13", t)
sys.stdout.write(t.rstrip("\n") + "\n")
')
    if [[ -n "${LAMBOOT_WRITE_SAMPLES:-}" ]]; then
        mkdir -p "$LAMBOOT_WRITE_SAMPLES"
        printf '%s\n' "$text" > "$LAMBOOT_WRITE_SAMPLES/$name.txt"
    else
        [ -f "$SAMPLES/$name.txt" ] || { echo "no sample $name.txt" >&2; return 1; }
        [ "$text" = "$(cat "$SAMPLES/$name.txt")" ] || { echo "$name.txt differs from a fresh run" >&2; diff <(printf '%s\n' "$text") "$SAMPLES/$name.txt" >&2 || true; return 1; }
    fi
}

diagnose_sample() {
    local name="$1"
    dc_isolate
    dc_materialize "$name" "$BATS_TEST_TMPDIR/fx"
    dc_host_stubs "$name" "$BATS_TEST_TMPDIR/fx"
    dc_scan_overrides "$BATS_TEST_TMPDIR/fx"
    dc_driver lamboot-diagnose "$DC_OVERRIDES"
    # A 512 MB ESP with 317 MB free, so the sample doesn't depend on the host's disk.
    dc_stub df 'case "$*" in *avail*) printf "Avail\n325000\n" ;; *size*) printf "1K-blocks\n524288\n" ;; esac'
}

@test "sample: lamboot-diagnose on a Fedora 45 guest with systemd-boot and kernels on the ESP" {
    lbt_dev_only docs/handoff
    diagnose_sample diagnose-fedora-391-sdboot
    run --separate-stderr lamboot-diagnose-driver --no-color --esp "$BATS_TEST_TMPDIR/fx/esp"
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample diagnose-fedora-391-sdboot
}

@test "sample: lamboot-diagnose on a Fedora 45 guest in Secure Boot setup mode" {
    lbt_dev_only docs/handoff
    diagnose_sample diagnose-fedora-140-setupmode
    run --separate-stderr lamboot-diagnose-driver --no-color --esp "$BATS_TEST_TMPDIR/fx/esp"
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample diagnose-fedora-140-setupmode
}

@test "sample: lamboot-diagnose on an Arch guest that boots a UKI" {
    lbt_dev_only docs/handoff
    diagnose_sample diagnose-arch-392-uki
    run --separate-stderr lamboot-diagnose-driver --no-color --esp "$BATS_TEST_TMPDIR/fx/esp"
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample diagnose-arch-392-uki
}

@test "sample: lamboot-doctor check on the setup-mode guest" {
    lbt_dev_only docs/handoff
    local name=diagnose-fedora-140-setupmode
    diagnose_sample "$name"
    cat > "$BATS_TEST_TMPDIR/doctor-overrides.sh" <<OVR
require_root() { :; }
acquire_run_lock() { :; }
detect_esp() { printf '%s' '$BATS_TEST_TMPDIR/fx/esp'; }
OVR
    dc_driver lamboot-doctor "$BATS_TEST_TMPDIR/doctor-overrides.sh"
    dc_stub lamboot-diagnose "exec '$DC_BIN/lamboot-diagnose-driver' --esp '$BATS_TEST_TMPDIR/fx/esp' \"\$@\""
    dc_stub lamboot-esp "exit 0"
    dc_stub lamboot-repair "exit 0"
    run --separate-stderr timeout 60 lamboot-doctor-driver check --no-repair --no-clean --no-color </dev/null
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample doctor-check-fedora-140-setupmode
}

@test "sample: lamboot-migrate verify and status on a healthy UEFI guest" {
    lbt_dev_only docs/handoff
    lbt_need jq
    migrate_setup
    export MIG_ESP="$BATS_TEST_TMPDIR/esp" MIG_FIRMWARE=uefi
    migrate_healthy_esp "$MIG_ESP"
    mkdir -p "$LAMBOOT_ETC_ROOT/boot"
    : > "$LAMBOOT_ETC_ROOT/boot/vmlinuz-6.12"
    export STUB_LSBLK_OUT=sda STUB_PTTYPE=gpt STUB_ROOT_FSTYPE=vfat STUB_ROOT_SOURCE="$BATS_TEST_TMPDIR/sda2" STUB_BACKING_DISKS=/dev/sda
    : > "$STUB_ROOT_SOURCE"
    export STUB_EFIBOOTMGR='BootCurrent: 0001\nBoot0001* fedora\tHD(1,GPT,x)/File(\\EFI\\fedora\\shimx64.efi)'
    export STUB_LSBLK_P="$BATS_TEST_DIRNAME/fixtures/small/migrate-lab02/fedora45.lsblk-P"
    export MIG_NO_TOOLS="sgdisk"
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" verify --no-color </dev/null
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample migrate-verify
    run --separate-stderr bash "$MIG_HARNESS/as-root.sh" "$MIG_TOOL" status --no-color </dev/null
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample migrate-status
}

@test "sample: lamboot-backup save then list on the lab guest's boot entries" {
    lbt_dev_only docs/handoff
    backup_setup
    backup_load_nvram "$BK_LAB/efibootmgr-v18-before.txt"
    backup_run save "$BATS_TEST_TMPDIR/boot-entries.json" --no-color
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample backup-save
    backup_run list --no-color
    { printf '%s\n' "$output"; printf '%s\n' "$stderr"; } | sample backup-list
}
