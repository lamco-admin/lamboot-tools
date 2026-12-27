#!/usr/bin/env bats
# lamboot-repair run, preview, --category, --finding and --reset-counter (R1).
# The site names `run`, `run --category esp|bootloader|nvram`, `run --finding
# ID`, `run --dry-run`, `run --auto --yes` and `preview`; diagnose suggests
# `lamboot-repair --reset-counter`. Each scopes the plan the way --fix-fstab
# already did, and none of them lets a skipped step touch the ESP.

load fixtures/small/repair-harness/helpers

setup() {
    rh_repair_setup
    BOOT="$RH_ESP/EFI/BOOT"
    CRASH="$LAMBOOT_EFIVARS_DIR/LamBootCrashCount-4c414d42-4f4f-5400-0000-000000000001"
    STATE="$LAMBOOT_EFIVARS_DIR/LamBootState-4c414d42-4f4f-5400-0000-000000000001"
    RO_OPTS="ro,relatime,fmask=0077,dmask=0077,codepage=437,iocharset=ascii,shortname=mixed,utf8,errors=remount-ro"
}

# A guest with three problems at once: a missing fallback loader, a read-only
# ESP with filesystem errors, and no fstab line for the ESP.
three_problems() {
    rm "$BOOT/BOOTX64.EFI"
    rh_mount_esp "$RO_OPTS"
    export STUB_FSCK_N_RC=1 STUB_FSCK_A_RC=0
    printf '/dev/vda1 / ext4 defaults 0 1\n' > "$LAMBOOT_ETC_ROOT/etc/fstab"
}

step_ids() { printf '%s' "$output" | jq -r '[.actions_taken[].action] | sort | join(" ")'; }

@test "run is the default action: run --auto --yes does what --auto --yes does" {
    rm "$BOOT/BOOTX64.EFI"
    rh_repair run --auto --yes </dev/null
    [ "$status" -eq 0 ]
    cmp "$BOOT/BOOTX64.EFI" "$RH_ESP/EFI/debian/shimx64.efi"
}

@test "run --dry-run changes nothing" {
    three_problems
    before=$(rh_tree "$RH_ESP")
    rh_repair run --dry-run </dev/null
    [ "$status" -eq 0 ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "preview shows the plan and equals --plan-only: same steps, nothing changed, exit 0" {
    three_problems
    before=$(rh_tree "$RH_ESP")
    rh_repair preview --json </dev/null
    [ "$status" -eq 0 ]
    a=$(step_ids)
    rh_repair --plan-only --json </dev/null
    [ "$a" = "$(step_ids)" ]
    [ -n "$a" ]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
    [ -z "$(rh_calls '^(umount|fsck.fat -a)')" ]
}

@test "--category esp plans only the esp steps" {
    three_problems
    rh_repair --category esp --dry-run --json </dev/null
    [ "$status" -eq 0 ]
    [ "$(step_ids)" = "repair.esp.fsck" ]
}

@test "--category fallback plans only the fallback step, and --category fstab only the fstab step" {
    three_problems
    rh_repair --category fallback --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fallback.install" ]
    rh_repair --category fstab --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fstab.add_esp" ]
}

@test "--category bootloader is the fallback loader and the boot entries, not the filesystem or fstab" {
    three_problems
    rh_repair --category bootloader --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fallback.install" ]
}

@test "--category takes a list and can be repeated" {
    three_problems
    rh_repair --category esp,fstab --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.esp.fsck repair.fstab.add_esp" ]
    rh_repair --category esp --category fallback --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.esp.fsck repair.fallback.install" ]
}

@test "--category esp --auto --yes runs the esp step and leaves the other problems alone" {
    three_problems
    rh_repair --category esp --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ "$(rh_calls '^fsck.fat -a' | wc -l)" -eq 1 ]
    [ ! -e "$BOOT/BOOTX64.EFI" ]
    ! grep -q '^UUID=AAAA-BBBB' "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "the backup of a scoped run holds only the files of the steps that ran" {
    three_problems
    rh_mount_esp
    rh_repair --category fstab --auto --json </dev/null
    [ "$status" -eq 0 ]
    dir=$(printf '%s' "$output" | jq -r '.backup_dir')
    [ -f "$dir/files$LAMBOOT_ETC_ROOT/etc/fstab" ]
    [ ! -e "$dir/files$BOOT/BOOTX64.EFI" ]
}

@test "an unknown category is a usage error that lists the real ones" {
    rh_repair --category bogus </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"esp"*"fallback"*"nvram"*"fstab"*"lamboot"*"bootloader"* ]]
    rh_repair --category </dev/null
    [ "$status" -eq 1 ]
}

@test "--finding ID plans the steps that remediate that finding, by the tool's own id or the one diagnose and esp use" {
    three_problems
    rh_repair --finding repair.fallback.missing --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fallback.install" ]
    rh_repair --finding esp.fallback_path --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fallback.install" ]
    rh_repair --finding repair.fstab.missing_esp --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fstab.add_esp" ]
}

@test "--finding with an unknown id exits 1 and names the ids it knows" {
    rh_repair --finding no.such.finding </dev/null
    [ "$status" -eq 1 ]
    [[ "$stderr" == *"unknown finding id"*"repair.fallback.missing"* ]]
    rh_repair --finding </dev/null
    [ "$status" -eq 1 ]
}

@test "--finding for a problem this system doesn't have says so and exits 3, changing nothing" {
    before=$(rh_tree "$RH_ESP")
    rh_repair --finding repair.fallback.missing --auto --yes </dev/null
    [ "$status" -eq 3 ]
    [[ "$output$stderr" == *"No repair actions needed"* ]]
    [ "$before" = "$(rh_tree "$RH_ESP")" ]
}

@test "--finding --auto --yes runs that fix only" {
    three_problems
    rh_mount_esp
    rh_repair --finding repair.fallback.missing --auto --yes </dev/null
    [ "$status" -eq 0 ]
    [ -f "$BOOT/BOOTX64.EFI" ]
    ! grep -q '^UUID=AAAA-BBBB' "$LAMBOOT_ETC_ROOT/etc/fstab"
}

@test "--category and --finding together keep only the steps both allow" {
    three_problems
    rh_repair --category fstab --finding repair.fallback.missing --dry-run </dev/null
    [ "$status" -eq 3 ]
}

@test "--reset-counter clears a counter that is below the threshold, and the state, with nothing else touched" {
    printf '\x07\x00\x00\x00\x02' > "$STATE"
    printf '\x07\x00\x00\x00\x02' > "$CRASH"
    rm "$BOOT/BOOTX64.EFI"
    rh_repair --reset-counter --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(od -An -t u1 -j4 -N1 "$CRASH" | tr -d ' ')" = 0 ]
    [ ! -e "$BOOT/BOOTX64.EFI" ]
}

@test "--reset-counter with a counter already at zero exits 3" {
    printf '\x07\x00\x00\x00\x02' > "$STATE"
    printf '\x07\x00\x00\x00\x00' > "$CRASH"
    rh_repair --reset-counter --auto </dev/null
    [ "$status" -eq 3 ]
}

@test "--finding vm.lamboot_crash_counter, the id diagnose emits, resets the counter the same way" {
    printf '\x07\x00\x00\x00\x02' > "$STATE"
    printf '\x07\x00\x00\x00\x02' > "$CRASH"
    rh_repair --finding vm.lamboot_crash_counter --auto </dev/null
    [ "$status" -eq 0 ]
    [ "$(od -An -t u1 -j4 -N1 "$CRASH" | tr -d ' ')" = 0 ]
}

@test "--reset-counter --dry-run clears nothing" {
    printf '\x07\x00\x00\x00\x02' > "$STATE"
    printf '\x07\x00\x00\x00\x02' > "$CRASH"
    rh_repair --reset-counter --dry-run </dev/null
    [ "$(od -An -t u1 -j4 -N1 "$CRASH" | tr -d ' ')" = 2 ]
}

@test "--fix-fstab still means --category fstab" {
    three_problems
    rh_mount_esp
    rh_repair --fix-fstab --dry-run --json </dev/null
    [ "$(step_ids)" = "repair.fstab.add_esp" ]
}
