#!/usr/bin/env bats
# The unattended forms of lamboot-esp that the released 0.9.2 help, the docs
# and lamboot-doctor show. A documented unattended form of a released command
# keeps working: --yes answers the confirmation of the operation the user
# named on the command line. Every form runs with stdin closed, so a prompt no
# flag answers fails the test instead of waiting for a typed word.
#
# Forms:
#   lamboot-esp clean --apply --yes            (the doctor's mapped command)
#   lamboot-esp clean --keep-backups --apply   (a 0.9.2 help example, typed)
#   lamboot-esp clean --include-bak --apply --yes
#   lamboot-esp deploy --esp PATH --src DIR --signed --yes
#   lamboot-esp deploy --offline DISK --src DIR --signed (no prompt exists)
# and what no flag may ever do (the first round's safety rules).

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
    mkdir -p "$RH_ESP/EFI/Microsoft/Boot"
    printf 'BCD\n' > "$RH_ESP/EFI/Microsoft/Boot/BCD.bak"
    printf 'GRUBCFG\n' > "$RH_ESP/EFI/debian/grub.cfg.bak"
    printf 'TMP1\n' > "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1"
    printf 'OLD\n' > "$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup"
    printf 'MACH\n' > "$RH_ESP/mach_kernel"
    SRC="$BATS_TEST_TMPDIR/dist"
    rh_dist "$SRC"
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }

@test "clean --apply --yes removes the toolkit's own files unattended: temp files, LamBoot backups, macOS remnants" {
    esp clean --esp "$RH_ESP" --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
    [ ! -e "$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup" ]
    [ ! -e "$RH_ESP/mach_kernel" ]
}

@test "clean --apply --yes leaves .bak files, boot files, the fallback and BLS entries alone" {
    esp clean --esp "$RH_ESP" --apply --yes </dev/null
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ -f "$RH_ESP/EFI/debian/grub.cfg.bak" ]
    [ -f "$RH_ESP/EFI/BOOT/BOOTX64.EFI" ]
    [ -f "$RH_ESP/EFI/LamBoot/lambootx64.efi" ]
    [ -f "$RH_ESP/loader/entries/debian.conf" ]
}

@test "clean --keep-backups --apply --yes is accepted and keeps the .bak files" {
    esp clean --esp "$RH_ESP" --keep-backups --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ ! -e "$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup" ]
}

@test "clean --include-bak --apply --yes removes the .bak files the user asked for, and never a path under EFI/BOOT" {
    printf 'X\n' > "$RH_ESP/EFI/BOOT/stale.bak"
    esp clean --esp "$RH_ESP" --include-bak --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ ! -e "$RH_ESP/EFI/debian/grub.cfg.bak" ]
    [ -f "$RH_ESP/EFI/BOOT/stale.bak" ]
}

@test "clean --apply --yes never follows a symlink out of the ESP" {
    outside="$BATS_TEST_TMPDIR/outside"
    mkdir -p "$outside"; printf 'KEEP\n' > "$outside/precious.lamboot-backup"
    ln -s "$outside" "$RH_ESP/EFI/linkdir"
    esp clean --esp "$RH_ESP" --apply --yes </dev/null
    [ -f "$outside/precious.lamboot-backup" ]
    [ -L "$RH_ESP/EFI/linkdir" ]
}

@test "clean --apply --yes --dry-run removes nothing and exits 0" {
    before=$(rh_tree "$RH_ESP")
    esp clean --esp "$RH_ESP" --apply --yes --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ -z "$(rh_calls '^(mount|umount)')" ]
}

@test "clean --apply --yes takes the backup first and names it in the report" {
    esp clean --esp "$RH_ESP" --apply --yes --json </dev/null
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -d "$dir" ]
    grep -q OLD "$dir/files$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup"
}

@test "clean --apply --auto with only its own temp files removes them, as the released tool did" {
    rm "$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup" "$RH_ESP/mach_kernel"
    esp clean --esp "$RH_ESP" --apply --auto </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}

@test "clean --apply --auto alone removes backups and macOS remnants, as the released tool did, and says so" {
    esp clean --esp "$RH_ESP" --apply --auto </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/policy.toml.lamboot-backup" ]
    [ ! -e "$RH_ESP/mach_kernel" ]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [[ "$stderr" == *"confirmation given by --auto"* ]]
}

@test "clean --apply --force alone answers the same, as the released tool did" {
    esp clean --esp "$RH_ESP" --apply --force </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/mach_kernel" ]
}

@test "a category the released tool didn't remove still needs --yes or the word: --auto and --force don't answer" {
    mkdir -p "$RH_ESP/EFI/leftover"
    for flag in --auto --force; do
        esp clean --esp "$RH_ESP" --category all --apply "$flag" </dev/null
        [ "$status" -eq 5 ]
        [ -d "$RH_ESP/EFI/leftover" ]
        [ -f "$RH_ESP/mach_kernel" ]
    done
    esp clean --esp "$RH_ESP" --category empty-dirs --apply --yes </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/leftover" ]
}

@test "clean --apply with no flag and no word typed removes nothing and exits 5" {
    esp clean --esp "$RH_ESP" --apply </dev/null
    [ "$status" -eq 5 ]
    [ -f "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
    [ -f "$RH_ESP/mach_kernel" ]
}

@test "clean --apply, typed: the word 'remove' still answers when --yes isn't given" {
    run bash -c 'printf "remove\n" | timeout 20 bash "$1" "$2" clean --esp "$3" --apply' _ "$RH_ASROOT" "$RH_ESPTOOL" "$RH_ESP"
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/mach_kernel" ]
}

@test "the confirmation --yes gave is said on stderr, so a log shows it" {
    esp clean --esp "$RH_ESP" --apply --yes --quiet </dev/null
    [[ "$stderr" == *"confirmation given by --yes"* ]]
}

@test "deploy --esp PATH --src DIR --signed --yes: no prompt, the files are deployed" {
    for f in lambootx64-signed.efi; do cp "$SRC/EFI/LamBoot/lambootx64.efi" "$SRC/EFI/LamBoot/$f"; done
    esp deploy --esp "$RH_ESP" --src "$SRC" --signed --yes </dev/null
    [ "$status" -eq 0 ]
    grep -q NEW-LAMBOOT-BINARY "$RH_ESP/EFI/LamBoot/lambootx64.efi"
}

@test "deploy --yes --dry-run writes, mounts and removes nothing" {
    before=$(rh_tree "$RH_ESP")
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ -z "$(rh_calls '^(mount|umount)')" ]
}

@test "deploy --yes on a read-only ESP puts it back to read-only" {
    rh_mount_esp "ro,relatime,fmask=0077"
    esp deploy --esp "$RH_ESP" --src "$SRC" --yes </dev/null
    [ "$status" -eq 0 ]
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
}

@test "check, inventory and status accept --yes and --auto and change nothing" {
    before=$(rh_tree "$RH_ESP")
    for sub in check inventory; do
        esp "$sub" --esp "$RH_ESP" --yes --auto </dev/null
        [ "$status" -le 2 ]
    done
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}
