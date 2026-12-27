#!/usr/bin/env bats
# lamboot-esp clean (T1-24). On the lab guest `clean --apply --yes` removed the
# Windows BCD.bak and a distro grub.cfg.bak, listed a file in the preview that
# the apply step then refused, deleted a file under a lowercase EFI/boot, and
# missed the temp files deploy leaves behind.

load fixtures/small/repair-harness/helpers

setup() {
    rh_setup
    rh_esp_installed
    rh_mount_esp
    mkdir -p "$RH_ESP/EFI/Microsoft/Boot"
    printf 'BCD\n' > "$RH_ESP/EFI/Microsoft/Boot/BCD.bak"
    printf 'GRUBCFG\n' > "$RH_ESP/EFI/debian/grub.cfg.bak"
    printf 'TMP1\n' > "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1"
    printf 'TMP2\n' > "$RH_ESP/EFI/LamBoot/x.efi.lamboot-esp-deploy.1234"
}

esp() { run --separate-stderr timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "$@"; }
typed() { printf '%s\n' "$1" | timeout 20 bash "$RH_ASROOT" "$RH_ESPTOOL" "${@:2}"; }

@test "clean keeps .bak files unless --include-bak, and lists both temp-file kinds" {
    esp clean --esp "$RH_ESP"
    [ "$status" -eq 0 ]
    [[ "$output$stderr" == *"y.efi.lamboot-tmp.1"* ]]
    [[ "$output$stderr" == *"x.efi.lamboot-esp-deploy.1234"* ]]
    [[ "$output$stderr" != *"BCD.bak"* ]]
    [[ "$output$stderr" != *"grub.cfg.bak"* ]]
}

@test "clean --apply --yes with only its own temp files removes them and keeps the .bak files" {
    esp clean --esp "$RH_ESP" --apply --yes
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
    [ ! -e "$RH_ESP/EFI/LamBoot/x.efi.lamboot-esp-deploy.1234" ]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ -f "$RH_ESP/EFI/debian/grub.cfg.bak" ]
}

@test "clean --include-bak lists the .bak files; --auto removes them, as the released clean did" {
    esp clean --esp "$RH_ESP" --include-bak
    [[ "$output$stderr" == *"BCD.bak"* ]]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    esp clean --esp "$RH_ESP" --include-bak --apply --auto </dev/null
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
}

@test "clean --include-bak removes them when the word is typed" {
    run typed remove clean --esp "$RH_ESP" --include-bak --apply
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ ! -e "$RH_ESP/EFI/debian/grub.cfg.bak" ]
}

@test "a wrong word typed removes nothing and exits 5" {
    run typed yes clean --esp "$RH_ESP" --include-bak --apply
    [ "$status" -eq 5 ]
    [ -f "$RH_ESP/EFI/Microsoft/Boot/BCD.bak" ]
    [ -f "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}

@test "files under a lowercase EFI/boot are protected exactly as under EFI/BOOT" {
    mv "$RH_ESP/EFI/BOOT" "$RH_ESP/EFI/boot"
    printf 'X\n' > "$RH_ESP/EFI/boot/stale.bak"
    esp clean --esp "$RH_ESP" --include-bak
    [[ "$output$stderr" != *"stale.bak"* ]]
    run typed remove clean --esp "$RH_ESP" --include-bak --apply
    [ -f "$RH_ESP/EFI/boot/stale.bak" ]
}

@test "the preview lists what apply removes and nothing apply would refuse" {
    printf 'X\n' > "$RH_ESP/EFI/BOOT/stale.bak"
    esp clean --esp "$RH_ESP" --include-bak
    preview=$(printf '%s\n%s' "$output" "$stderr" | grep -c 'lamboot-tmp\|lamboot-esp-deploy\|\.bak' || true)
    run typed remove clean --esp "$RH_ESP" --include-bak --apply
    [[ "$output$stderr" != *"refusing to remove"* ]]
    [ "$preview" -ge 4 ]
}

@test "clean never follows a symlink out of the ESP and never removes what it points at" {
    outside="$BATS_TEST_TMPDIR/outside"
    mkdir -p "$outside"; printf 'KEEP\n' > "$outside/precious.bak"
    ln -s "$outside" "$RH_ESP/EFI/linkdir"
    ln -s "$outside/precious.bak" "$RH_ESP/EFI/LamBoot/evil.lamboot-tmp.9"
    run typed remove clean --esp "$RH_ESP" --include-bak --apply
    [ -f "$outside/precious.bak" ]
    [ ! -e "$RH_ESP/EFI/LamBoot/evil.lamboot-tmp.9" ]
    [ -L "$RH_ESP/EFI/linkdir" ]
}

@test "clean --apply --dry-run changes nothing, asks nothing and prints no success line" {
    before=$(rh_tree "$RH_ESP")
    esp clean --esp "$RH_ESP" --include-bak --apply --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [[ "$stderr" == *"would remove"* ]]
    [[ "$output$stderr" != *"Removed "* ]]
    [ -z "$(rh_calls '^mount')" ]
}

@test "a read-only ESP is remounted for the removal and put back" {
    rh_mount_esp "ro,relatime"
    esp clean --esp "$RH_ESP" --apply --yes
    [ "$status" -eq 0 ]
    [[ "$(cut -f4 "$RH_MNT")" == ro,* ]]
    [ ! -e "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}

@test "clean --apply backs up what it removes first, and a failed backup removes nothing" {
    esp clean --esp "$RH_ESP" --apply --yes --json
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    grep -q TMP1 "$dir/files$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1"
    printf 'TMP1\n' > "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1"
    chmod 0500 "$LAMBOOT_BACKUP_ROOT"
    esp clean --esp "$RH_ESP" --apply --yes
    chmod 0700 "$LAMBOOT_BACKUP_ROOT"
    [ "$status" -eq 4 ]
    [ -f "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}

@test "clean --apply refuses with exit 8 while another run holds the lock" {
    lbt_need flock
    ( exec 9>>"$LAMBOOT_LOCK_FILE"; flock -n 9 && sleep 4 ) &
    holder=$!
    sleep 0.5
    esp clean --esp "$RH_ESP" --apply --yes
    kill "$holder" 2>/dev/null || true; wait "$holder" 2>/dev/null || true
    [ "$status" -eq 8 ]
    [ -f "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}

@test "esp check counts the same files clean would remove" {
    esp check --esp "$RH_ESP" --json
    n=$(printf '%s' "$output" | jq -r '[.findings[] | select(.id == "esp.stale.interrupted_tmp") | .context.count] | add')
    [ "$n" -eq 2 ]
    printf '%s' "$output" | jq -e '[.findings[] | select(.message | test("bak"))] | length == 0' >/dev/null
}

@test "a file name with a quote and a space is listed and removed as one name" {
    odd='EFI/LamBoot/odd "name" x.lamboot-tmp.5'
    printf 'ODD\n' > "$RH_ESP/$odd"
    esp clean --esp "$RH_ESP" --json
    [ "$status" -eq 0 ]
    printf '%s' "$output" | jq -e --arg f "$RH_ESP/$odd" '.findings[] | select(.id == "esp.clean.preview") | .context.files | index($f) != null' >/dev/null
    esp clean --esp "$RH_ESP" --apply --yes
    [ "$status" -eq 0 ]
    [ ! -e "$RH_ESP/$odd" ]
}

@test "a name with a newline is one entry in the preview, and apply refuses it (the backup can't hold it) with nothing removed" {
    odd=$'EFI/LamBoot/odd\nx.lamboot-tmp.5'
    printf 'ODD\n' > "$RH_ESP/$odd"
    esp clean --esp "$RH_ESP" --json
    printf '%s' "$output" | jq -e '.findings[] | select(.id == "esp.clean.preview") | .context.files | length == 3' >/dev/null
    esp clean --esp "$RH_ESP" --apply --yes
    [ "$status" -eq 4 ]
    [ -e "$RH_ESP/$odd" ]
    [ -e "$RH_ESP/EFI/LamBoot/y.efi.lamboot-tmp.1" ]
}
