#!/usr/bin/env bats
# lamboot-repair rollback and --interactive (R2). A repair run saves a backup
# directory (the files its steps may change, the efibootmgr listing when it
# touches NVRAM) and, when it writes to the ESP, the ESP's tree. `rollback`
# replays that backup: the saved files come back byte for byte, what the run
# created is removed from the run's own list only, and what it doesn't know
# about stays.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
}

files_of() { rh_tree "$1" | grep '^f '; }

# A bare LamBoot as the fallback under Secure Boot: the repair replaces it with
# shim and keeps the old one as BOOTX64.EFI.pre-repair-TIME (a file it creates).
bare_lamboot_fallback() {
    rh_fake_lamboot "$BOOT/BOOTX64.EFI" BARE
}

rollback() { rh_repair rollback "$@" </dev/null; }

@test "repair, then rollback: the ESP's files are the fixture's bytes again, and the file the run created is gone" {
    bare_lamboot_fallback
    rm "$BOOT/mmx64.efi"
    before=$(files_of "$RH_ESP")
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$before" != "$(files_of "$RH_ESP")" ]
    ls "$BOOT" | grep -q 'pre-repair'
    rollback --yes
    [ "$status" -eq 0 ]
    [ "$before" = "$(files_of "$RH_ESP")" ]
    ! ls "$BOOT" | grep -q 'pre-repair'
}

@test "rollback restores a file outside the ESP (fstab) byte for byte" {
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    cp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.orig"
    rh_repair --fix-fstab --auto </dev/null
    [ "$status" -eq 0 ]
    ! cmp -s "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.orig"
    rollback --yes
    [ "$status" -eq 0 ]
    cmp "$LAMBOOT_ETC_ROOT/etc/fstab" "$BATS_TEST_TMPDIR/fstab.orig"
}

@test "--dry-run prints what rollback would do and changes nothing" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    after=$(rh_tree "$RH_ESP")
    rollback --dry-run
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"restore"* && "$stderr" == *"nothing was changed"* ]]
    [ "$after" = "$(rh_tree "$RH_ESP")" ]
}

@test "without --yes and without the word typed, nothing is rolled back and the exit is 5" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    after=$(rh_tree "$RH_ESP")
    rollback
    [ "$status" -eq 5 ]
    [ "$after" = "$(rh_tree "$RH_ESP")" ]
}

@test "the word 'rollback' typed answers when --yes isn't given" {
    bare_lamboot_fallback
    before=$(files_of "$RH_ESP")
    rh_repair --auto --yes </dev/null
    rh_repair_typed rollback rollback
    [ "$status" -eq 0 ]
    [ "$before" = "$(files_of "$RH_ESP")" ]
}

@test "a second rollback of the same run finds nothing to do (exit 3)" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    rollback --yes
    [ "$status" -eq 0 ]
    rollback --yes
    [ "$status" -eq 3 ]
}

@test "a file someone added to the ESP after the run stays, and --prune removes it" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    printf 'LATER\n' > "$RH_ESP/EFI/LamBoot/added-later.efi"
    rollback --yes
    [ "$status" -eq 0 ]
    [ -f "$RH_ESP/EFI/LamBoot/added-later.efi" ]
    [[ "$stderr" == *"newer than the run"* ]]
    rm "$RH_ESP/EFI/LamBoot/added-later.efi"
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    printf 'LATER\n' > "$RH_ESP/EFI/LamBoot/added-later.efi"
    rollback --yes --prune
    [ ! -e "$RH_ESP/EFI/LamBoot/added-later.efi" ]
}

@test "rollback saves the state it replaces under its own tool name, so the repair run stays the newest repair backup" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    run_dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-* | head -n1)
    rollback --yes
    [ "$status" -eq 0 ]
    [ -d "$run_dir" ]
    [ "$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-rollback-* | wc -l)" -eq 1 ]
    [ "$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-[0-9]* | wc -l)" -eq 1 ]
}

@test "a backup that doesn't verify is refused with exit 4 and nothing is changed" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    run_dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-* | head -n1)
    f=$(find "$run_dir/files" -type f | head -n1)
    printf 'X' >> "$f"
    after=$(rh_tree "$RH_ESP")
    rollback --yes
    [ "$status" -eq 4 ]
    [[ "$output$stderr" == *"doesn't verify"* ]]
    [ "$after" = "$(rh_tree "$RH_ESP")" ]
}

@test "with no repair backup there is nothing to roll back (exit 3)" {
    rollback --yes
    [ "$status" -eq 3 ]
}

@test "a run id names the run, and a bad id or a path that isn't a repair backup is refused" {
    bare_lamboot_fallback
    rh_repair --auto --yes </dev/null
    run_dir=$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-* | head -n1)
    id="${run_dir##*/lamboot-repair-}"
    rollback "$id" --dry-run
    [ "$status" -eq 0 ]
    rollback "$run_dir" --dry-run
    [ "$status" -eq 0 ]
    rollback "../../etc" --dry-run
    [ "$status" -eq 1 ]
    rollback "/etc" --dry-run
    [ "$status" -eq 1 ]
    mkdir -m 0700 "$BATS_TEST_TMPDIR/lamboot-repair-elsewhere"
    rollback "$BATS_TEST_TMPDIR/lamboot-repair-elsewhere" --dry-run
    [ "$status" -eq 4 ]
}

@test "rollback of a run that only changed fstab and never touched the ESP leaves the ESP's tree alone" {
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
    rh_repair --fix-fstab --auto </dev/null
    [ ! -d "$(ls -d "$LAMBOOT_BACKUP_ROOT"/lamboot-repair-* | head -n1)/esp" ]
    printf 'KEEP\n' > "$RH_ESP/EFI/LamBoot/mine.efi"
    rollback --yes
    [ "$status" -eq 0 ]
    [ -f "$RH_ESP/EFI/LamBoot/mine.efi" ]
}

@test "the ESP is saved before the first change, and a snapshot that can't be taken stops the run with nothing changed" {
    bare_lamboot_fallback
    before=$(rh_tree "$RH_ESP")
    mode=$(stat -c %a "$RH_ESP/EFI/debian/grubx64.efi")
    chmod 0000 "$RH_ESP/EFI/debian/grubx64.efi"
    rh_repair --auto --yes </dev/null
    chmod "$mode" "$RH_ESP/EFI/debian/grubx64.efi"
    [ "$status" -eq 4 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "the backup directory of a run that wrote the ESP verifies, with its esp/ tree" {
    bare_lamboot_fallback
    rh_repair --auto --yes --json </dev/null
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -f "$dir/esp/esp-manifest.tsv" ]
    [ -f "$dir/esp-mount" ]
    [ -f "$dir/esp-created.list" ]
    grep -q 'pre-repair' "$dir/esp-created.list"
}

# A stateful efibootmgr: --create adds Boot0005 LamBoot and a BootOrder; -B and
# -o and -O edit the state, -v prints it.
nvram_stub() {
    export NVRAM_STATE="$BATS_TEST_TMPDIR/nvram.state"
    printf 'order=\nentries=\n' > "$NVRAM_STATE"
    cat > "$BATS_TEST_TMPDIR/stubs/efibootmgr" <<'STUB'
#!/bin/bash
printf '%s\n' "efibootmgr $*" >> "$STUB_LOG"
order=$(sed -n 's/^order=//p' "$NVRAM_STATE"); entries=$(sed -n 's/^entries=//p' "$NVRAM_STATE")
save() { printf 'order=%s\nentries=%s\n' "$order" "$entries" > "$NVRAM_STATE"; }
case "$1" in
    --create) entries="${entries:+$entries,}0005"; order="${order:+$order,}0005"; save ;;
    --bootorder) order="$2"; save ;;
    -o) order="$2"; save ;;
    -O) order=""; save ;;
    -B) n="$3"; entries=$(tr ',' '\n' <<< "$entries" | grep -v "^$n$" | paste -sd,); order=$(tr ',' '\n' <<< "$order" | grep -v "^$n$" | paste -sd,); save ;;
    *) [ -n "$order" ] && echo "BootOrder: $order"
       for n in ${entries//,/ }; do printf 'Boot%s* LamBoot\tHD(1,GPT)/File(\\EFI\\LamBoot\\lambootx64.efi)\n' "$n"; done ;;
esac
exit 0
STUB
    chmod +x "$BATS_TEST_TMPDIR/stubs/efibootmgr"
}

@test "rollback deletes the LamBoot boot entry the run created and puts BootOrder back as it was (unset)" {
    nvram_stub
    rh_repair --auto </dev/null
    [ "$status" -eq 0 ]
    grep -q 'entries=0005' "$NVRAM_STATE"
    grep -q 'order=0005' "$NVRAM_STATE"
    rollback --yes
    [ "$status" -eq 0 ]
    grep -q 'entries=$' "$NVRAM_STATE"
    grep -q 'order=$' "$NVRAM_STATE"
}

@test "rollback leaves a boot entry that the run didn't create, even one called LamBoot" {
    nvram_stub
    rh_repair --auto </dev/null
    printf 'order=0005,0007\nentries=0005,0007\n' > "$NVRAM_STATE"
    rollback --yes
    [ "$status" -eq 0 ]
    grep -q 'entries=0007' "$NVRAM_STATE"
    grep -q 'order=0007' "$NVRAM_STATE"
}

# The run changed boot entries, and the rollback can't: the firmware's part is
# skipped and said, the files still come back.
nvram_unreachable() {
    local why="$1"
    nvram_stub
    bare_lamboot_fallback
    before=$(files_of "$RH_ESP")
    rh_repair --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$before" != "$(files_of "$RH_ESP")" ]
    grep -q 'entries=0005' "$NVRAM_STATE"
    case "$why" in
        bios) export RH_FIRMWARE=bios ;;
        noefivarfs) export RH_EFIVARFS=absent ;;
        fails) printf '#!/bin/bash\nexit 2\n' > "$BATS_TEST_TMPDIR/stubs/efibootmgr" ;;
    esac
    rollback --yes
    [ "$status" -eq 0 ]
    [ "$before" = "$(files_of "$RH_ESP")" ]
    grep -q 'entries=0005' "$NVRAM_STATE"
    [[ "$stderr" == *"boot entries can't be read or changed"* ]]
}

@test "rollback under BIOS restores the files and says the boot entries were left" {
    nvram_unreachable bios
    [[ "$stderr" == *"booted under BIOS"* ]]
}

@test "rollback without efivarfs restores the files and says the boot entries were left" {
    nvram_unreachable noefivarfs
}

@test "rollback when efibootmgr -v fails restores the files and says the boot entries were left" {
    nvram_unreachable fails
    [[ "$stderr" == *"efibootmgr -v failed"* ]]
}

# ── --interactive ───────────────────────────────────────────────────────

ro_esp_two_problems() {
    rm "$BOOT/BOOTX64.EFI"
    rh_mount_esp "ro,relatime,fmask=0077,dmask=0077"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0
}

answers() { local a="$1"; shift; run --separate-stderr bash -c 'printf "%b" "$1" | timeout 30 bash "$2" "$3" "${@:4}"' _ "$a" "$RH_ASROOT" "$RH_REPAIR" "$@"; }

@test "--interactive with n skips the step, with y runs it, and each question names the step" {
    rm "$BOOT/BOOTX64.EFI"
    answers 'n\n' --interactive
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    [[ "$stderr" == *"Run step 1 of 1"* && "$stderr" == *"[y/N]"* ]]
    [ "$status" -eq 5 ]
    answers 'y\n' --interactive
    [ "$status" -eq 0 ]
    [ -f "$BOOT/BOOTX64.EFI" ]
}

@test "--interactive with no answer (end of input) skips every step" {
    rm "$BOOT/BOOTX64.EFI"
    rh_repair --interactive </dev/null
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    [ "$status" -eq 5 ]
}

@test "--interactive asks per step: n for the filesystem step, y for the fallback" {
    ro_esp_two_problems
    answers 'n\ny\n' --interactive
    [ -z "$(rh_calls '^(umount|fsck.fat -a)')" ]
    [ -f "$BOOT/BOOTX64.EFI" ]
}

@test "--interactive: a y doesn't stand in for the typed word of the step that unmounts the ESP" {
    ro_esp_two_problems
    answers 'y\nno\nn\n' --interactive
    [ -z "$(rh_calls '^umount')" ]
    answers 'y\nunmount\ny\n' --interactive
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
}

@test "--interactive with --auto is a usage error, and a preview asks nothing" {
    rh_repair --interactive --auto </dev/null
    [ "$status" -eq 1 ]
    rm "$BOOT/BOOTX64.EFI"
    rh_repair preview --interactive </dev/null
    [ "$status" -eq 0 ]
    [[ "$stderr" != *"[y/N]"* ]]
}
