#!/usr/bin/env bats
# lamboot-esp option handling through the shared loop: a value flag with no
# value, an unknown flag, a bare "--" and the exit codes of deploy's source
# checks (T1-09, T5-08, T1-30).

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
}

esp() { run --separate-stderr timeout 10 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

@test "every value flag as the last word is a usage error (exit 1), none spins" {
    for opt in --esp --src --driver --manifest-version --manifest-distro; do
        esp check "$opt"
        [ "$status" -eq 1 ] || { echo "$opt exited $status" >&2; return 1; }
        [[ "$stderr" == *"$opt needs a value"* ]]
    done
}

@test "an unknown option exits 1 instead of being ignored" {
    esp check --bogus
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown option: --bogus"* ]]
}

@test "an unknown subcommand exits 1" {
    esp frobnicate
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown subcommand: frobnicate"* ]]
}

@test "a bare -- ends the options, and a word after it is refused, not run" {
    esp check --dry-run -- --apply
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unexpected argument after --"* ]]
}

@test "deploy without --src is a usage error with exit 1, not 5 (user declined)" {
    esp deploy --esp "$RH_ESP"
    [ "$status" -eq 1 ]
    [[ "$output" == *"--src DIR is required"* ]]
}

@test "deploy with a --src that isn't a directory exits 1" {
    esp deploy --esp "$RH_ESP" --src "$BATS_TEST_TMPDIR/nope"
    [ "$status" -eq 1 ]
}

@test "--opt value forms still reach the tool: --esp, --src and --driver" {
    rh_dist "$BATS_TEST_TMPDIR/dist"
    printf 'DRV\n' > "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/modules/m1.efi"
    mkdir -p "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/drivers"
    printf 'DRV\n' > "$BATS_TEST_TMPDIR/dist/EFI/LamBoot/drivers/ext4_x64.efi"
    esp deploy --esp "$RH_ESP" --src "$BATS_TEST_TMPDIR/dist" --driver ext4_x64.efi --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"would add EFI/LamBoot/drivers/ext4_x64.efi"* ]]
}

@test "no text in either tool points at a repair --apply flag that doesn't exist" {
    ! grep -n -- 'lamboot-repair[^"]*--apply' "$RH_ESPTOOL" "$RH_REPAIR"
}
